param(
    [Parameter(Mandatory)] [string] $Jar,
    [Parameter(Mandatory)] [string] $StageResources,
    [Parameter(Mandatory)] [string] $AngularBrowser
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression.FileSystem
$jarPath = (Resolve-Path -LiteralPath $Jar).Path
$stagePath = (Resolve-Path -LiteralPath $StageResources).Path
$webPath = (Resolve-Path -LiteralPath $AngularBrowser).Path
$prefix = 'BOOT-INF/classes/'
$rules = Import-PowerShellDataFile -LiteralPath (Join-Path $PSScriptRoot 'ReleaseRules.psd1')
$excluded = $rules.Exclusions
$emailPattern = '(?i)[\w.+-]+@([a-z0-9.-]+\.[a-z]{2,})'
$reservedAddress = '(?i)^(?:[\w.-]+\.)?example\.(?:com|net|org)$|\.(?:test|invalid|example)$'
$signatureRules = [ordered]@{
    PrivateKey = '-----BEGIN (?:[A-Z]+ )*PRIVATE KEY-----'
    BCrypt = '\$2[aby]\$\d{2}\$[A-Za-z0-9./]{53}'
    JWT = '\beyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}'
    CloudKey = 'AIza[A-Za-z0-9_-]{35}|\b(?:AKIA|ASIA)[A-Z0-9]{16}\b'
    GitHubToken = '\b(?:gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{50,})\b'
    OpenAiKey = '\bsk-(?:proj-|svcacct-)?[A-Za-z0-9_-]{32,}\b'
    SlackToken = '\bxox[baprs]-[A-Za-z0-9-]{16,}\b'
    JDBC = 'jdbc:postgresql://'
    LocalWorkspace = '(?i)C:[\\/]+' + 'Users[\\/]+' + 'LENOVO[\\/]'
    StakeholderFixture = 'APEX PLAN 59 fictional stakeholder candidate'
    InlineSourceMap = 'sourceMappingURL=data:'
}

function Get-ZipEntryHash($Entry) {
    $stream = $Entry.Open()
    try { [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($stream)) }
    finally { $stream.Dispose() }
}

function Read-ZipEntry($Entry) {
    $reader = [IO.StreamReader]::new($Entry.Open())
    try { $reader.ReadToEnd() }
    finally { $reader.Dispose() }
}

function Find-Signatures([string] $Name, [string] $Content, [switch] $CheckLiterals) {
    foreach ($rule in $signatureRules.Keys) {
        $count = [regex]::Matches($Content, $signatureRules[$rule]).Count
        if ($count) { [pscustomobject]@{Entry = $Name; Rule = $rule; Count = $count} }
    }
    if ($CheckLiterals) {
        $count = @([regex]::Matches($Content, $emailPattern) | Where-Object { $_.Groups[1].Value -notmatch $reservedAddress }).Count
        if ($count) { [pscustomobject]@{Entry = $Name; Rule = 'NonReservedEmail'; Count = $count} }
        $count = [regex]::Matches($Content, '(?im)^[ \t]*(?:[\w.-]+\.)?(?:password|passwd|secret|api[-_.]?key|token)[ \t]*[:=][ \t]*(?![ \t]*(?:\$\{|#|\r?$))\S[^\r\n]*').Count
        if ($count) { [pscustomobject]@{Entry = $Name; Rule = 'CredentialSettingReview'; Count = $count} }
    }
}

$zip = [IO.Compression.ZipFile]::OpenRead($jarPath)
try {
    $entries = @($zip.Entries | Where-Object Name)
    $app = @($entries | Where-Object { $_.FullName.StartsWith($prefix) })
    $libs = @($entries | Where-Object { $_.FullName.StartsWith('BOOT-INF/lib/') })
    $expectedResources = @{}
    foreach ($f in Get-ChildItem -LiteralPath $stagePath -File -Recurse -Force) {
        $rel = [IO.Path]::GetRelativePath($stagePath, $f.FullName).Replace('\','/')
        if ($rel -notin $excluded) { $expectedResources[$rel] = $f.FullName }
    }
    $resourceMismatch = @(foreach ($rel in $expectedResources.Keys) {
        $e = $zip.GetEntry($prefix + $rel)
        if (!$e -or (Get-ZipEntryHash $e) -ne (Get-FileHash -LiteralPath $expectedResources[$rel]).Hash) { $rel }
    })
    $unexpected = @($app | Where-Object {
        $rel = $_.FullName.Substring($prefix.Length)
        !$expectedResources.ContainsKey($rel) -and $rel -notlike 'com/tbm/careerpathlearning/*.class'
    } | Select-Object -ExpandProperty FullName)
    $webFiles = @(Get-ChildItem -LiteralPath $webPath -File -Recurse -Force)
    $webEntries = @($app | Where-Object { $_.FullName.StartsWith($prefix + 'static/') })
    $webMismatch = @(foreach ($f in $webFiles) {
        $rel = [IO.Path]::GetRelativePath($webPath, $f.FullName).Replace('\','/')
        $e = $zip.GetEntry($prefix + 'static/' + $rel)
        if (!$e -or (Get-ZipEntryHash $e) -ne (Get-FileHash -LiteralPath $f.FullName).Hash) { $rel }
    })
    $suspiciousNames = @($entries | Where-Object {
        $_.Name -match '(?i)^\.env(?:\.|$)|\.(dump|backup|har|log|jks|p12|pfx|pem|key|map|docx?|pdf|pptx?|zip)$|^application-test\.|(?:test-classes|surefire|jacoco|junit|mockito|testcontainers|greenmail|(^|/)h2-)' -or
        $_.FullName -match '(?i)/(?:outputs|uploads|target|node_modules)/' -or
        $_.Name -cmatch '(?:Tests?|IT)(?:\$[^/]+)?\.class$'
    } | Select-Object -ExpandProperty FullName)
    $duplicateEntries = @($entries | Group-Object -Property FullName -CaseSensitive | Where-Object Count -gt 1 | Select-Object -ExpandProperty Name)
    $templateEntries = @($app | Where-Object { $_.FullName -like "$($prefix)data-upload-template/*.xlsx" })
    $templateInspection = @(foreach ($e in $templateEntries) {
        $s = $e.Open()
        try {
            $inner = [IO.Compression.ZipArchive]::new($s, [IO.Compression.ZipArchiveMode]::Read)
            try {
                $shared = $inner.GetEntry('xl/sharedStrings.xml')
                $examples = if ($shared) { [regex]::Matches((Read-ZipEntry $shared), '(?i)apex-demo-\d+@example\.com').Count } else { 0 }
                $extras = @($inner.Entries | Where-Object FullName -match '(?i)(embeddings/|externalLinks/|vbaProject\.|customXml/|connections\.xml)' | Select-Object -ExpandProperty FullName)
                [pscustomobject]@{Name=$e.Name; FictionalAddresses=$examples; UnexpectedParts=$extras}
            } finally { $inner.Dispose() }
        } finally { $s.Dispose() }
    })
    $findings = @(foreach ($e in $app) {
        if ($e.Name -match '(?i)\.xlsx$') {
            $s = $e.Open()
            try {
                $inner = [IO.Compression.ZipArchive]::new($s, [IO.Compression.ZipArchiveMode]::Read)
                try {
                    foreach ($part in $inner.Entries | Where-Object Name -match '\.(?:xml|rels)$') {
                        Find-Signatures ($e.FullName + ':' + $part.FullName) (Read-ZipEntry $part) -CheckLiterals
                    }
                } finally { $inner.Dispose() }
            } finally { $s.Dispose() }
        } elseif ($e.Name -match '(?i)\.(class|js|css|json|html|xml|svg|txt|properties|ya?ml|sql|md)$') {
            Find-Signatures $e.FullName (Read-ZipEntry $e) -CheckLiterals:($e.Name -match '(?i)\.(sql|ya?ml|properties)$' -or $e.FullName -like "$($prefix)appraisal-insight/*")
        }
    })
    $required = @('application.yml','application-uat.yml','messages.properties','logback-spring.xml','static/index.html',
        'db/training-patches/P012__course_categories.sql',
        'db/migration/annual-kpi/V56__attitude_configuration_assignment_activity.sql',
        'com/tbm/careerpathlearning/CareerPathLearningBackendApplication.class',
        'com/tbm/careerpathlearning/controller/EmployeeAppraisalInsightController.class',
        'com/tbm/careerpathlearning/service/appraisalinsight/EmployeeInsightEvidenceService.class',
        'com/tbm/careerpathlearning/service/appraisalinsight/EmployeeInsightSettings.class',
        'com/tbm/careerpathlearning/service/appraisalinsight/GeminiDispatchGate.class',
        'com/tbm/careerpathlearning/service/GeminiClient.class')
    $config = Read-ZipEntry ($zip.GetEntry($prefix + 'application.yml'))
    $contractEntry = $zip.GetEntry($prefix + 'com/tbm/careerpathlearning/service/appraisalinsight/AppraisalInsightContract.class')
    $contractVerified = [bool]($contractEntry -and ((Read-ZipEntry $contractEntry).Contains('appraisal-v2')) -and
        ($zip.GetEntry($prefix + 'com/tbm/careerpathlearning/service/appraisalinsight/AppraisalInsightContract$Analysis.class')) -and
        ($zip.GetEntry($prefix + 'com/tbm/careerpathlearning/service/appraisalinsight/AppraisalInsightContract$Section.class')))
    if (!$contractVerified) { throw 'Required appraisal contract classes/version missing' }
    $manifest = Read-ZipEntry ($zip.GetEntry('META-INF/MANIFEST.MF'))
    $schedulerSwitches = [ordered]@{}
    foreach ($check in @(@('SchedulerConfig','apex.scheduling.enabled'), @('TrainingScheduler','training.workflow-scheduler.enabled'),
        @('EvaluationCycleAutoScheduler','evaluation.cycle-scheduler.enabled'), @('KpiNotificationScheduler','annual-kpi.notification-scheduler.enabled'))) {
        $e = $zip.GetEntry($prefix + 'com/tbm/careerpathlearning/scheduler/' + $check[0] + '.class')
        $schedulerSwitches[$check[1]] = [bool]($e -and (Read-ZipEntry $e).Contains($check[1]))
    }
    if (@($schedulerSwitches.Values | Where-Object { $_ -ne $true }).Count) {
        throw 'Required scheduler configuration switches missing'
    }
    $traceDisabled = $true
    foreach ($logger in @('me.paulschwarz.springdotenv','com.tbm.careerpathlearning.aspect.LoggingAspect','org.hibernate.orm.jdbc.bind')) {
        if ($config -notmatch ('(?m)^    ' + [regex]::Escape($logger) + ': OFF\r?$')) { $traceDisabled = $false }
    }
    $traceDisabled = $traceDisabled -and ($config -match '(?m)^      mail\.debug: false\r?$') -and
        ($config -match '(?m)^    org\.springframework\.boot\.context\.config: INFO\r?$')
    [pscustomobject]@{
        Jar = [IO.Path]::GetFileName($jarPath)
        SHA256 = (Get-FileHash -LiteralPath $jarPath).Hash.ToLowerInvariant()
        AppraisalContractVerified = $contractVerified
        CredentialTraceLoggingDisabled = [bool]$traceDisabled
        Bytes = (Get-Item -LiteralPath $jarPath).Length
        ApplicationFiles = $app.Count
        DependencyJars = $libs.Count
        AllZipFiles = $entries.Count
        ExcludedMigrationsPresent = @($app | Where-Object Name -match '^V(?:10|21|22|24)__' | Select-Object -ExpandProperty FullName)
        FlywaySqlFiles = @($app | Where-Object { $_.FullName -like "${prefix}db/migration/*.sql" }).Count
        TrainingPatchSqlFiles = @($app | Where-Object { $_.FullName -like "${prefix}db/training-patches/*.sql" }).Count
        AngularFilesOnDisk = $webFiles.Count
        AngularEntriesInJar = $webEntries.Count
        AngularHashMismatches = $webMismatch
        StagedResourceHashMismatches = $resourceMismatch
        UnexpectedAppEntries = $unexpected
        SuspiciousNames = $suspiciousNames
        DuplicateEntries = $duplicateEntries
        MissingRequiredEntries = @($required | Where-Object { !$zip.GetEntry($prefix + $_) })
        Templates = $templateInspection
        TemplateMismatches = @($rules.Templates.Keys | Where-Object {
            $name = $_
            $entry = $templateInspection | Where-Object Name -eq $name
            !$entry -or $entry.FictionalAddresses -ne $rules.Templates[$name]
        })
        BootLauncher = ($manifest -match '(?m)^Main-Class: org\.springframework\.boot\.loader\.launch\.JarLauncher\r?$')
        FlywayDisabled = ($config -match '(?m)^  flyway:\r?\n    enabled: false\r?$')
        TrainingPatchesDisabled = ($config -match '(?m)^training:\r?\n  schema-patches:\r?\n    enabled: false\r?$')
        HibernateValidate = ($config -match '(?m)^      ddl-auto: validate\r?$')
        GeminiKeyExternal = $config.Contains('${GEMINI_API_KEY:}')
        GeminiLoopbackDefault = $config.Contains('${GEMINI_BASE_URL:http://127.0.0.1:9}')
        BackgroundJobSwitches = $schedulerSwitches
        ConfigPlaceholdersPreserved = ($config.Contains('${DB_PASS}') -and $config.Contains('${JWT_SECRET}'))
        SignatureFindings = $findings
    } | ConvertTo-Json -Depth 6
} finally { $zip.Dispose() }
