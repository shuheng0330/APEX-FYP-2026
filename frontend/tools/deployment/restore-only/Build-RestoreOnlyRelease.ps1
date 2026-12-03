[CmdletBinding()]
param(
    [Parameter(Mandatory)] [ValidatePattern('^[0-9a-fA-F]{40}$')] [string] $Revision,
    [Parameter(Mandatory)] [ValidatePattern('^[A-Za-z0-9][A-Za-z0-9._-]*$')] [string] $RunId,
    [Parameter(Mandatory)] [string] $DatasetDumpPath,
    [Parameter(Mandatory)] [string] $DatasetArchivePath,
    [string] $JavaHome = 'C:/Program Files/Java/jdk-21',
    [string] $PgRestore = 'C:/Program Files/PostgreSQL/18/bin/pg_restore.exe',
    [switch] $PrepareOnly
)

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
$rules = Import-PowerShellDataFile -LiteralPath (Join-Path $PSScriptRoot 'ReleaseRules.psd1')
$front = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '../../..')).Path
$repo = Split-Path -Parent $front
$run = Join-Path $front "outputs/apex-restore-release/$RunId"
$stage = Join-Path $run 'private-stage'
$logs = Join-Path $run 'logs'

function Get-ReleaseHash([string] $Path) {
    (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}
function Get-ReleaseToolHash([string] $Path) {
    $text = [IO.File]::ReadAllText($Path) -replace '\r\n', [string][char]10
    [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($text))).ToLowerInvariant()
}
function Assert-ReleaseExit([string] $Label) {
    if ($LASTEXITCODE -ne 0) { throw "$Label failed (exit $LASTEXITCODE)" }
}
function Invoke-ReleaseCommand([string] $Command, [string[]] $Arguments, [string] $Log) {
    & $Command @Arguments *> (Join-Path $logs $Log)
    Assert-ReleaseExit "$Command (see $Log)"
}
function Assert-ReleaseInput([string] $Path, [string] $ExpectedHash) {
    if (!(Test-Path -LiteralPath $Path -PathType Leaf)) { throw 'A sealed dataset input is missing' }
    if ((Get-ReleaseHash $Path) -ne $ExpectedHash) { throw 'Sealed dataset hash mismatch' }
}
function Assert-ReleaseToolMatch([string[]] $Mismatches, [bool] $PreparationOnly) {
    if ($Mismatches.Count -and !$PreparationOnly) {
        throw 'Release tooling differs from the selected commit. Commit reviewed tooling before Step 11.'
    }
}
function Assert-ReleaseSourcePaths([string[]] $Paths, [string[]] $AllowedRoots) {
    foreach ($path in $Paths) {
        if (!$path -or $path -match '(^|/)\.\.(/|$)|[\\\r\n]' -or
            !@($AllowedRoots | Where-Object { $path -eq $_ -or $path.StartsWith($_ + '/', [StringComparison]::Ordinal) }).Count) {
            throw 'Source inventory contains an unexpected path'
        }
        if ($path -match '(?i)(^|/)(outputs|uploads|private|private-stage|target|node_modules|\.git)(/|$)|(^|/)\.env($|\.)|\.(dump|backup|har|log|jks|p12|pfx|pem|key|dpapi|zip|docx?|pdf)$' -or
            ($path.StartsWith('frontend/src/environments/') -and $path -notin @(
                'frontend/src/environments/environment.example.ts', 'frontend/src/environments/environment.uat.example.ts'))) {
            throw "Private/generated source input refused: $path"
        }
    }
}
function Read-ReleaseBackendReports([string] $Directory, [string[]] $ExpectedSuites) {
    $reports = @(Get-ChildItem -LiteralPath $Directory -Filter 'TEST-*.xml' -File)
    $rows = @(foreach ($file in $reports) {
        $suite = ([xml](Get-Content -LiteralPath $file.FullName -Raw)).testsuite
        if (!$suite -or !$suite.HasAttribute('tests') -or !$suite.HasAttribute('failures') -or
            !$suite.HasAttribute('errors') -or !$suite.HasAttribute('skipped')) { throw 'Incomplete backend test report' }
        [pscustomobject]@{suite=[string]$suite.name; tests=[int]$suite.tests; failures=[int]$suite.failures;
            errors=[int]$suite.errors; skipped=[int]$suite.skipped}
    })
    $names = @($rows | ForEach-Object { ($_.suite -split '\.')[-1] })
    if ($rows.Count -ne $ExpectedSuites.Count -or
        @(Compare-Object ($ExpectedSuites | Sort-Object) ($names | Sort-Object)).Count -or
        @($rows | Where-Object { $_.tests -le 0 -or $_.failures -or $_.errors -or $_.skipped }).Count) {
        throw 'Required backend regressions missing, failed, empty or skipped'
    }
    [ordered]@{tests=($rows | Measure-Object tests -Sum).Sum; failures=0; errors=0; skipped=0; suites=$rows}
}
function Read-ReleaseFrontendLog([string] $Path) {
    $text = (Get-Content -LiteralPath $Path -Raw) -replace '\x1b\[[0-9;]*[A-Za-z]', ''
    $total = [regex]::Matches($text, '(?m)^TOTAL:\s+(\d+)\s+SUCCESS\s*$')
    $progress = [regex]::Matches($text, 'Executed (\d+) of (\d+)')
    if ($total.Count -ne 1 -or [int]$total[0].Groups[1].Value -le 0 -or !$progress.Count -or
        $text -match '(?i)\b(FAILED|DISCONNECTED|SKIPPED|ERROR)\b') { throw 'Frontend regressions failed or did not complete' }
    $last = $progress[$progress.Count - 1]
    $count = [int]$total[0].Groups[1].Value
    if ([int]$last.Groups[1].Value -ne $count -or [int]$last.Groups[2].Value -ne $count) {
        throw 'Frontend regression count mismatch'
    }
    [ordered]@{tests=$count; failures=0; skipped=0}
}
function Assert-ReleaseAudit($Audit) {
    $arrays = @('ExcludedMigrationsPresent','AngularHashMismatches','StagedResourceHashMismatches','UnexpectedAppEntries',
        'SuspiciousNames','DuplicateEntries','MissingRequiredEntries','TemplateMismatches','SignatureFindings')
    $booleans = @('BootLauncher','FlywayDisabled','TrainingPatchesDisabled','HibernateValidate','GeminiKeyExternal',
        'GeminiLoopbackDefault','ConfigPlaceholdersPreserved','AppraisalContractVerified','CredentialTraceLoggingDisabled')
    foreach ($name in $arrays + $booleans + @('Templates','BackgroundJobSwitches','AngularEntriesInJar','AngularFilesOnDisk')) {
        if (!$Audit.PSObject.Properties[$name]) { throw "Incomplete artifact inspection: $name" }
    }
    foreach ($name in $arrays) { if (@($Audit.$name).Count) { throw "Release held: $name" } }
    foreach ($name in $booleans) { if ($Audit.$name -ne $true) { throw "Release held: $name" } }
    if ($Audit.AngularEntriesInJar -ne $Audit.AngularFilesOnDisk -or $Audit.AngularFilesOnDisk -le 0 -or
        @($Audit.Templates).Count -ne $rules.ExpectedTemplateCount -or
        @($Audit.Templates | Where-Object { @($_.UnexpectedParts).Count }).Count -or
        @($Audit.BackgroundJobSwitches.PSObject.Properties).Count -ne 4 -or
        @($Audit.BackgroundJobSwitches.PSObject.Properties | Where-Object { $_.Value -ne $true }).Count) {
        throw 'Release held: runtime resources, workbooks or scheduler switches do not match'
    }
}
function Replace-ReleaseLine([string] $Text, [string] $Before, [string] $After) {
    $pattern = [regex]::new('(?m)^' + [regex]::Escape($Before) + '(?=\r?$)')
    if ($pattern.Matches($Text).Count -ne 1) { throw 'A committed configuration anchor changed; review the recipe' }
    $pattern.Replace($Text, [Text.RegularExpressions.MatchEvaluator] { param($m) $After })
}

if ($PSVersionTable.PSVersion.Major -lt 7) { throw 'PowerShell 7 is required' }
if (Test-Path -LiteralPath $run) { throw 'RunId already exists; preserve it and choose a new ID' }
$commit = (& git --no-optional-locks -C $repo rev-parse "$Revision^{commit}").Trim()
Assert-ReleaseExit 'Git commit resolution'
$commitTime = (& git --no-optional-locks -C $repo show -s --format=%cI $commit).Trim()
Assert-ReleaseExit 'Git commit date'
$dump = (Resolve-Path -LiteralPath $DatasetDumpPath).Path
$archive = (Resolve-Path -LiteralPath $DatasetArchivePath).Path
Assert-ReleaseInput $dump $rules.ApprovedDatasetSha256
Assert-ReleaseInput $archive $rules.ApprovedArchiveSha256
$pgVersion = (& $PgRestore --version).Trim()
Assert-ReleaseExit 'pg_restore version'
if ($pgVersion -notmatch '\b18\.\d+\b') { throw 'PostgreSQL 18 client tools are required' }
# Offline archive inspection only. Never pass --dbname.
$ledger = @(& $PgRestore --data-only --table=flyway_schema_history --file=- $dump | ForEach-Object {
    $cols = $_ -split '\t'
    if ($cols.Count -eq 10 -and $cols[1] -match '^\d+$') {
        [pscustomobject]@{version=[int]$cols[1]; type=$cols[3]; success=($cols[9] -eq 't')}
    }
})
Assert-ReleaseExit 'Offline Flyway ledger inspection'
if (($ledger.version -join ',') -ne ((26..56) -join ',') -or $ledger[0].type -ne 'BASELINE' -or
    @($ledger | Where-Object { !$_.success }).Count) { throw 'Sealed V26-V56 ledger mismatch' }

$toolHashes = [ordered]@{}
foreach ($name in $rules.PermanentTools) {
    $toolHashes[$name] = Get-ReleaseToolHash (Join-Path $PSScriptRoot $name)
}
$inputs = @($rules.SourceInputs) + @($rules.PermanentTools | ForEach-Object { "frontend/tools/deployment/restore-only/$_" })
$treeText = (& git --no-optional-locks -C $repo ls-tree -r -z $commit -- @inputs) -join ''
Assert-ReleaseExit 'Committed input inventory'
$inventory = @(foreach ($entry in $treeText.Split([char]0, [StringSplitOptions]::RemoveEmptyEntries)) {
    if ($entry -notmatch '^(100644|100755) blob ([0-9a-f]{40})\t([^\r\n]+)$') { throw 'Unsupported source entry (including symlinks)' }
    [pscustomobject]@{path=$Matches[3]; gitObject=$Matches[2]}
})
if (!$inventory.Count) { throw 'Committed source inventory is empty' }
Assert-ReleaseSourcePaths @($inventory.path) $inputs
$expectedSuites = @($rules.BackendJobSuites) + @($rules.BackendApplicationSuites)
foreach ($suite in $expectedSuites) {
    if (@($inventory | Where-Object { $_.path -like "backend/src/test/java/*/$suite.java" }).Count -ne 1) {
        throw "Required committed backend suite missing: $suite"
    }
}
foreach ($spec in $rules.FrontendSpecs) {
    if ("frontend/$spec" -notin $inventory.path) { throw "Required committed frontend spec missing: $spec" }
}

$environmentBefore = @{}
function Set-ReleaseProcessValue([string] $Name, [string] $Value) {
    if (!$environmentBefore.ContainsKey($Name)) { $environmentBefore[$Name] = [Environment]::GetEnvironmentVariable($Name, 'Process') }
    [Environment]::SetEnvironmentVariable($Name, $Value, 'Process')
}
try {
    Set-ReleaseProcessValue 'JAVA_HOME' (Resolve-Path -LiteralPath $JavaHome).Path
    Set-ReleaseProcessValue 'NG_CLI_ANALYTICS' 'false'
    $javaVersion = (& (Join-Path $env:JAVA_HOME 'bin/java.exe') -version 2>&1 | Select-Object -First 1).ToString()
    Assert-ReleaseExit 'Java version'
    if ($javaVersion -notmatch 'version "21\.') { throw 'Java 21 is required' }
    $nodeVersion = (& node --version).Trim()
    Assert-ReleaseExit 'Node version'
    if ($nodeVersion -notmatch '^v22\.') { throw 'Node 22 is required' }
    $npmVersion = (& npm.cmd --version).Trim()
    Assert-ReleaseExit 'npm version'

    New-Item -ItemType Directory -Path $stage,$logs | Out-Null
    $sourceZip = Join-Path $run 'committed-source.zip'
    & git --no-optional-locks -C $repo archive --format=zip "--output=$sourceZip" $commit -- @inputs
    Assert-ReleaseExit 'Committed source archive'
    Expand-Archive -LiteralPath $sourceZip -DestinationPath $stage
    $actualPaths = @(Get-ChildItem -LiteralPath $stage -Recurse -File -Force |
        ForEach-Object { [IO.Path]::GetRelativePath($stage, $_.FullName).Replace('\','/') })
    if (@(Compare-Object ($inventory.path | Sort-Object) ($actualPaths | Sort-Object)).Count) {
        throw 'Extracted source does not match the committed inventory'
    }
    $inventory | ConvertTo-Json -Depth 3 | Set-Content -LiteralPath (Join-Path $logs 'source-inventory.json') -Encoding utf8
    $stagedTools = Join-Path $stage 'frontend/tools/deployment/restore-only'
    $toolMismatches = @($rules.PermanentTools | Where-Object {
        $toolHashes[$_] -ne (Get-ReleaseToolHash (Join-Path $stagedTools $_))
    })
    Assert-ReleaseToolMatch $toolMismatches $PrepareOnly.IsPresent
    . (Join-Path $stagedTools 'Protect-TemplateExamples.ps1')
    $fe = Join-Path $stage 'frontend'
    $be = Join-Path $stage 'backend'
    $resources = Join-Path $be 'src/main/resources'
    $web = Join-Path $fe 'dist/frontend/browser'
    $lf = [string][char]10
    $environment = @'
export const environment = {
  production: true,
  apiBaseUrl: '/api',
  authBaseUrl: '/auth',
  googleMaps: { apiKey: '', libraries: [], version: 'weekly' },
};
'@
    New-Item -ItemType Directory -Force (Join-Path $fe 'src/environments') | Out-Null
    Set-Content -LiteralPath (Join-Path $fe 'src/environments/environment.uat.ts') -Value $environment -Encoding utf8
    Set-Content -LiteralPath (Join-Path $fe 'src/environments/environment.ts') -Value "export { environment } from './environment.uat';" -Encoding utf8

    $configPath = Join-Path $resources 'application.yml'
    $config = Get-Content -LiteralPath $configPath -Raw
    $config = Replace-ReleaseLine $config '      ddl-auto: update' '      ddl-auto: validate'
    if ($config -notmatch '(?m)^  flyway:\r?\n    enabled: false\r?$' -or $config -match '(?m)^training:') {
        throw 'Committed Flyway/Training defaults changed; review the recipe'
    }
    $config = Replace-ReleaseLine $config '  api-key: ${GEMINI_API_KEY}' '  api-key: ${GEMINI_API_KEY:}'
    $config = Replace-ReleaseLine $config '  base-url: ${GEMINI_BASE_URL:https://generativelanguage.googleapis.com/v1beta}' '  base-url: ${GEMINI_BASE_URL:http://127.0.0.1:9}'
    $config = Replace-ReleaseLine $config '    me.paulschwarz.springdotenv: DEBUG' ("    me.paulschwarz.springdotenv: OFF" + $lf +
        "    com.tbm.careerpathlearning.aspect.LoggingAspect: OFF" + $lf + "    org.hibernate.orm.jdbc.bind: OFF")
    $config = Replace-ReleaseLine $config '      mail.debug: true' '      mail.debug: false'
    $config = Replace-ReleaseLine $config '    org.springframework.boot.context.config: DEBUG' '    org.springframework.boot.context.config: INFO'
    $config += $lf + 'training:' + $lf + '  schema-patches:' + $lf + '    enabled: false' + $lf
    Set-Content -LiteralPath $configPath -Value $config -Encoding utf8 -NoNewline

    $pom = Join-Path $be 'pom.xml'
    $xml = [Xml.Linq.XDocument]::Load($pom, [Xml.Linq.LoadOptions]::PreserveWhitespace)
    $xmlns = $xml.Root.Name.NamespaceName
    $profiles = $xml.Root.Element([Xml.Linq.XName]::Get('profiles', $xmlns))
    if (!$profiles -or @($profiles.Elements() | Where-Object Value -match '^restore-only-rehearsal').Count) {
        throw 'Committed Maven profiles changed; review the recipe'
    }
    foreach ($rel in $rules.Exclusions) {
        if (!(Test-Path -LiteralPath (Join-Path $resources $rel) -PathType Leaf)) { throw "Missing original migration: $rel" }
    }
    $excludes = ($rules.Exclusions | ForEach-Object { '<exclude>' + [Security.SecurityElement]::Escape($_) + '</exclude>' }) -join ''
    $profile = [Xml.Linq.XElement]::Parse('<profile xmlns="' + $xmlns + '"><id>restore-only-rehearsal</id><build>' +
        '<finalName>apex-restore-only-rehearsal</finalName><resources><resource><directory>${project.basedir}/src/main/resources</directory>' +
        '<filtering>false</filtering><excludes>' + $excludes + '</excludes></resource></resources></build></profile>')
    $profiles.AddFirst($profile)
    $xml.Save($pom, ([Xml.Linq.SaveOptions]::DisableFormatting -bor [Xml.Linq.SaveOptions]::OmitDuplicateNamespaces))
    $sanitised = @(Protect-TemplateExamples (Join-Path $resources 'data-upload-template') $rules.Templates)
    $preparation = [ordered]@{state='PREPARED_ONLY_NO_TESTS_OR_ARTIFACT'; sourceRevision=$commit;
        sourceArchiveSha256=(Get-ReleaseHash $sourceZip); sourceFiles=$inventory.Count; sourceOverlays=@();
        recipeVersion=$rules.RecipeVersion; recipeSha256=$toolHashes; recipeHashEncoding='UTF-8 text; LF normalised';
        toolingMatchesCommit=($toolMismatches.Count -eq 0); toolingMismatches=$toolMismatches;
        dataset=[ordered]@{sha256=$rules.ApprovedDatasetSha256; archiveSha256=$rules.ApprovedArchiveSha256; included=$false};
        backendSuites=$expectedSuites; frontendSpecs=$rules.FrontendSpecs; sanitisedTemplates=$sanitised}
    $preparation | ConvertTo-Json -Depth 7 | Set-Content -LiteralPath (Join-Path $run 'preparation.json') -Encoding utf8
    if ($PrepareOnly) {
        Assert-ReleaseInput $dump $rules.ApprovedDatasetSha256
        Assert-ReleaseInput $archive $rules.ApprovedArchiveSha256
        Write-Output 'Prepared committed source and staged safeguards only. No tests, build, release or external calls.'
        return
    }

    $safeEnvironment = @{DB_URL='jdbc:h2:mem:apex_test;MODE=PostgreSQL;DATABASE_TO_LOWER=TRUE;DEFAULT_NULL_ORDERING=HIGH;DB_CLOSE_DELAY=-1';
        DB_USER='sa'; DB_PASS=''; MAIL_HOST='127.0.0.1'; MAIL_PORT='9'; MAIL_USERNAME='unused'; MAIL_PASSWORD='unused';
        MAIL_STARTTLS='false'; MAIL_FROM_NO_REPLY='release-test@example.test'; APP_NAME='APEX'; FRONTEND_ORIGIN='http://127.0.0.1:9';
        JWT_SECRET='local-only-test-signing-key-not-a-deployment-secret-0123456789'; GEMINI_API_KEY='offline-test-not-a-provider-key';
        GEMINI_BASE_URL='http://127.0.0.1:9'; FILE_UPLOAD_DIR='target/test-uploads'; TEMPLATE_DIR='data-upload-template/';
        SPRING_APPLICATION_JSON=''; SPRING_CONFIG_LOCATION=''; SPRING_CONFIG_ADDITIONAL_LOCATION=''; SPRING_CONFIG_IMPORT=''}
    foreach ($key in $safeEnvironment.Keys) { Set-ReleaseProcessValue $key $safeEnvironment[$key] }
    foreach ($item in @(Get-ChildItem Env: | Where-Object Name -match '^APEX_.*POSTGRES_TEST$')) {
        Set-ReleaseProcessValue $item.Name $null
    }
    $baseArgs = @('--offline','--batch-mode','-Prestore-only-rehearsal',
        '-Dlogging.level.com.tbm.careerpathlearning.aspect.LoggingAspect=OFF',
        '-Dlogging.level.me.paulschwarz.springdotenv=OFF','-Dlogging.level.org.hibernate.orm.jdbc.bind=OFF',
        '-Dgemini.api-key=offline-test-not-a-provider-key','-Dgemini.base-url=http://127.0.0.1:9')
    Push-Location $be
    try {
        $mvnVersion = @(& ./mvnw.cmd --offline --version | Select-String 'Apache Maven' | ForEach-Object Line)[0]
        Assert-ReleaseExit 'Maven version'
        # Job-switch tests exercise defaults in mocked contexts; do not force their switches off.
        Invoke-ReleaseCommand './mvnw.cmd' ($baseArgs + @("-Dtest=$($rules.BackendJobSuites -join ',')",'test')) 'backend-job-tests.log'
        $contained = @('-Dspring.profiles.active=test','-Dspring.config.location=classpath:/',
            '-Dspring.datasource.url=jdbc:h2:mem:apex_test;MODE=PostgreSQL;DATABASE_TO_LOWER=TRUE;DEFAULT_NULL_ORDERING=HIGH;DB_CLOSE_DELAY=-1',
            '-Dspring.datasource.username=sa','-Dspring.datasource.password=','-Dspring.datasource.driver-class-name=org.h2.Driver',
            '-Dspring.jpa.database-platform=org.hibernate.dialect.H2Dialect','-Dspring.jpa.hibernate.ddl-auto=create-drop',
            '-Dspring.flyway.enabled=false','-Dserver.address=127.0.0.1','-Dserver.ssl.enabled=false',
            '-Dspring.mail.host=127.0.0.1','-Dspring.mail.port=9','-Dspring.mail.username=unused','-Dspring.mail.password=unused',
            '-Dspring.mail.properties[mail.smtp.auth]=false','-Dspring.mail.properties[mail.smtp.starttls.enable]=false',
            '-Dspring.mail.properties[mail.smtp.starttls.required]=false','-Dspring.mail.properties[mail.debug]=false',
            '-Dapex.scheduling.enabled=false','-Dannual-kpi.notification-scheduler.enabled=false',
            '-Dannual-kpi.review-period-scheduler.enabled=false','-Dtraining.workflow-scheduler.enabled=false',
            '-Devaluation.cycle-scheduler.enabled=false','-Dtraining.daily-jobs.enabled=false','-Dtraining.schema-patches.enabled=false',
            '-Dtraining.generation.resume-on-startup=false','-Dtraining.notifications.email-enabled=false',
            '-Dappraisal.insight.employee.enabled=false','-Dappraisal.insight.synthetic-enabled=false','-Dgemini.coordination.enabled=false')
        Invoke-ReleaseCommand './mvnw.cmd' ($baseArgs + $contained + @("-Dtest=$($rules.BackendApplicationSuites -join ',')",'test')) 'backend-application-tests.log'
        $backendEvidence = Read-ReleaseBackendReports (Join-Path $be 'target/surefire-reports') $expectedSuites
    } finally { Pop-Location }

    Push-Location $fe
    try {
        Invoke-ReleaseCommand 'npm.cmd' @('ci','--offline','--no-audit','--no-fund') 'npm-ci.log'
        $frontendArgs = @('run','test','--','--watch=false','--browsers=ChromeHeadless','--progress=false')
        foreach ($spec in $rules.FrontendSpecs) { $frontendArgs += "--include=$spec" }
        Invoke-ReleaseCommand 'npm.cmd' $frontendArgs 'frontend-tests.log'
        $frontendEvidence = Read-ReleaseFrontendLog (Join-Path $logs 'frontend-tests.log')
        $frontendEvidence.specs = $rules.FrontendSpecs
        Invoke-ReleaseCommand 'npm.cmd' @('run','build','--','--configuration=uat') 'angular-build.log'
    } finally { Pop-Location }
    if (!(Test-Path -LiteralPath (Join-Path $web 'index.html') -PathType Leaf)) { throw 'Missing Angular browser build' }
    $static = Join-Path $resources 'static'
    if (Test-Path -LiteralPath $static) { throw 'Committed static assets are not accepted; use the staged Angular build' }
    Copy-Item -LiteralPath $web -Destination $static -Recurse
    Push-Location $be
    try {
        Invoke-ReleaseCommand './mvnw.cmd' @('--offline','--batch-mode','-Prestore-only-rehearsal',
            "-Dproject.build.outputTimestamp=$commitTime",'package','-DskipTests') 'maven-package.log'
    } finally { Pop-Location }
    $jar = Join-Path $be 'target/apex-restore-only-rehearsal.jar'
    $inspectionJson = & (Join-Path $stagedTools 'Inspect-RestoreOnlyJar.ps1') -Jar $jar -StageResources $resources -AngularBrowser $web
    $inspectionJson | Set-Content -LiteralPath (Join-Path $logs 'jar-inspection.json') -Encoding utf8
    $audit = $inspectionJson | ConvertFrom-Json
    Assert-ReleaseAudit $audit
    Assert-ReleaseInput $dump $rules.ApprovedDatasetSha256
    Assert-ReleaseInput $archive $rules.ApprovedArchiveSha256
    foreach ($name in $rules.PermanentTools) {
        if ((Get-ReleaseToolHash (Join-Path $PSScriptRoot $name)) -ne $toolHashes[$name]) { throw 'Release tooling changed during the run' }
    }

    $release = Join-Path $run 'release'
    $candidate = Join-Path $run 'private-release'
    if (!([IO.Path]::GetFullPath((Join-Path $candidate $audit.Jar))).StartsWith($candidate + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase) -or
        !([IO.Path]::GetFullPath($release)).StartsWith($run + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) {
        throw 'Unexpected release publication path'
    }
    New-Item -ItemType Directory -Path $candidate | Out-Null
    $package = Join-Path $candidate $audit.Jar
    Copy-Item -LiteralPath $jar -Destination $package
    if ((Get-ReleaseHash $package) -ne $audit.SHA256) { throw 'Published artifact hash mismatch' }
    $packageJson = Get-Content -LiteralPath (Join-Path $fe 'package-lock.json') -Raw | ConvertFrom-Json -AsHashtable
    $manifest = [ordered]@{format='apex-restore-only-release/v2'; recipeVersion=$rules.RecipeVersion;
        state='BUILT_REGRESSIONS_AND_STATIC_AUDIT_PASSED_RUNTIME_NOT_VERIFIED'; builtAtUtc=[DateTime]::UtcNow.ToString('o');
        sourceRevision=$commit; sourceArchiveSha256=$preparation.sourceArchiveSha256; sourceFiles=$inventory.Count; sourceOverlays=@();
        recipeSha256=$toolHashes; recipeHashEncoding=$preparation.recipeHashEncoding; toolingMatchesCommit=$true;
        focusedRegression=[ordered]@{backend=$backendEvidence; frontend=$frontendEvidence};
        knownFrontendLimitations=$rules.KnownFrontendFailures; mavenOutputTimestamp=$commitTime;
        tools=[ordered]@{git=(& git --version); powershell=$PSVersionTable.PSVersion.ToString(); java=$javaVersion;
            node=$nodeVersion; npm=$npmVersion; maven=$mvnVersion; postgres=$pgVersion;
            angular=$packageJson.packages['node_modules/@angular/core'].version; springBoot='3.5.0'};
        dataset=[ordered]@{included=$false; name='stakeholder-baseline.dump'; sha256=$rules.ApprovedDatasetSha256;
            archiveSha256=$rules.ApprovedArchiveSha256; flywayBaseline=26; lastFlywayVersion=56; lastTrainingPatch='P005'};
        artifact=[ordered]@{file=$audit.Jar; location="outputs/apex-restore-release/$RunId/release/$($audit.Jar)"; sha256=$audit.SHA256; bytes=$audit.Bytes};
        excludedResourcePaths=$rules.Exclusions; sanitisedTemplates=$sanitised; inspection=$audit;
        runtime=[ordered]@{flyway=$false; automaticTrainingPatches=$false; hibernateDdlAuto='validate'; appProfile='uat';
            mapsKeyIncluded=$false; templateDirectory='data-upload-template/'; credentialTraceLoggingDisabled=$true};
        limitations=@('Restore-only fictional UAT, not a fresh installer or production migration policy',
            'Focused regression gate, not a full-suite pass', 'No startup, HTTPS or live external-service verification in packaging',
            'Apply P006-P012 separately through the reviewed upgrade procedure before current Training use',
            'Private AI source registration and approval are separate deployment tasks')}
    $manifestPath = Join-Path $candidate 'release-manifest.json'
    $manifest | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath $manifestPath -Encoding utf8
    $readback = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
    if ($readback.artifact.sha256 -ne (Get-ReleaseHash $package) -or $readback.sourceRevision -ne $commit) {
        throw 'Release manifest readback mismatch'
    }
    [IO.Directory]::Move($candidate, $release)
    Write-Output ("Artifact: " + (Join-Path $release $audit.Jar))
    Write-Output "SHA-256: $($audit.SHA256)"
} finally {
    foreach ($name in $environmentBefore.Keys) {
        [Environment]::SetEnvironmentVariable($name, $environmentBefore[$name], 'Process')
    }
}
