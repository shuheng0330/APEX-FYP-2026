[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $Revision,
    [Parameter(Mandatory)] [ValidatePattern('^[A-Za-z0-9][A-Za-z0-9._-]*$')] [string] $RunId,
    [string] $JavaHome = 'C:/Program Files/Java/jdk-21',
    [string] $PgRestore = 'C:/Program Files/PostgreSQL/18/bin/pg_restore.exe',
    [switch] $WithBackgroundJobSwitches,
    [switch] $WithLogoutRevocation,
    [switch] $WithSpaRouting,
    [switch] $WithAppraisalValidatorFix,
    [switch] $WithAppraisalContract
)

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
$rules = Import-PowerShellDataFile -LiteralPath (Join-Path $PSScriptRoot 'ReleaseRules.psd1')
. (Join-Path $PSScriptRoot 'Protect-TemplateExamples.ps1')
$front = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '../../..')).Path
$repo = Split-Path -Parent $front
$run = Join-Path $front "outputs/apex-restore-release/$RunId"
$stage = Join-Path $run 'private-stage'
$logs = Join-Path $run 'logs'
$dataset = Join-Path $front 'docs/stakeholder-uat/20261116-candidate'
$immutable = @{}
function Get-Sha([string] $Path) { (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant() }
function Assert-Exit([string] $Label) { if ($LASTEXITCODE -ne 0) { throw "$Label failed (exit $LASTEXITCODE)" } }
function Invoke-Logged([string] $Command, [string[]] $Arguments, [string] $Log) {
    & $Command @Arguments *> (Join-Path $logs $Log)
    Assert-Exit "$Command (see $Log)"
}
function Replace-StagedLine([string] $Source, [string] $Before, [string] $After) {
    $p = [regex]::new('(?m)^' + [regex]::Escape($Before) + '(?=\r?$)')
    if ($p.Matches($Source).Count -ne 1) { throw 'A base configuration anchor changed; update the packaging recipe' }
    $p.Replace($Source, [Text.RegularExpressions.MatchEvaluator] { param($m) $After })
}

if (Test-Path -LiteralPath $run) { throw 'RunId already exists; use a new directory' }
if ($Revision -notmatch '^[0-9a-fA-F]{40}$') { throw 'Supply a full Git commit SHA' }
$commit = (& git --no-optional-locks -C $repo rev-parse "$Revision^{commit}").Trim()
Assert-Exit 'Git commit resolution'
$commitTime = (& git --no-optional-locks -C $repo show -s --format=%cI $commit).Trim()
Assert-Exit 'Git commit date'
$dump = Join-Path $dataset 'stakeholder-baseline.dump'
$archive = Join-Path $dataset 'stakeholder-dataset-v3.zip'
$immutable[$dump] = Get-Sha $dump
$immutable[$archive] = Get-Sha $archive
if ($immutable[$dump] -ne $rules.ApprovedDatasetSha256 -or $immutable[$archive] -ne $rules.ApprovedArchiveSha256) {
    throw 'Sealed dataset does not match the approved pair'
}
foreach ($rel in @($rules.Exclusions) + @($rules.Templates.Keys | ForEach-Object { "data-upload-template/$_" })) {
    $p = Join-Path $repo "backend/src/main/resources/$rel"
    $immutable[$p] = Get-Sha $p
}

$pgVersion = (& $PgRestore --version).Trim()
Assert-Exit 'pg_restore version'
if ($pgVersion -notmatch '\b18\.\d+\b') { throw 'PostgreSQL 18 client tools are required' }
# Do not add --dbname: this reads the archive only and never connects to PostgreSQL.
$ledger = @(& $PgRestore --data-only --table=flyway_schema_history --file=- $dump | ForEach-Object {
    $cols = $_ -split "`t"
    if ($cols.Count -eq 10 -and $cols[1] -match '^\d+$') {
        [pscustomobject]@{Version=[int]$cols[1]; Type=$cols[3]; Success=($cols[9] -eq 't')}
    }
})
Assert-Exit 'Offline Flyway archive inspection'
if (($ledger.Version -join ',') -ne ((26..56) -join ',') -or $ledger[0].Type -ne 'BASELINE' -or @($ledger | Where-Object { !$_.Success }).Count) {
    throw 'The sealed Flyway ledger does not match the approved successful V26-V56 history'
}

$env:JAVA_HOME = (Resolve-Path -LiteralPath $JavaHome).Path
$env:NG_CLI_ANALYTICS = 'false'
$javaVersion = (& (Join-Path $env:JAVA_HOME 'bin/java.exe') -version 2>&1 | Select-Object -First 1).ToString()
Assert-Exit 'Java version'
if ($javaVersion -notmatch 'version "21\.') { throw 'Java 21 is required' }
$nodeVersion = (& node --version).Trim()
Assert-Exit 'Node version'
if ($nodeVersion -notmatch '^v22\.') { throw 'Node 22 is required' }
$npmVersion = (& npm.cmd --version).Trim()
Assert-Exit 'npm version'

New-Item -ItemType Directory -Path $stage,$logs | Out-Null
$inputs = @('frontend/angular.json','frontend/package.json','frontend/package-lock.json','frontend/tsconfig.json',
    'frontend/tsconfig.app.json','frontend/tsconfig.spec.json','frontend/src','frontend/public','backend/pom.xml',
    'backend/.mvn','backend/mvnw.cmd','backend/src')
$stageZip = Join-Path $stage 'tracked-build-inputs.zip'
Write-Output "Staging $commit in $RunId"
& git --no-optional-locks -C $repo archive --format=zip "--output=$stageZip" $commit -- @inputs
Assert-Exit 'Git archive'
Expand-Archive -LiteralPath $stageZip -DestinationPath $stage
$sourceOverlay = $null
if ($WithBackgroundJobSwitches) {
    $patch = Join-Path $PSScriptRoot 'background-job-switches.patch'
    $stagePath = [IO.Path]::GetRelativePath($repo,$stage).Replace('\','/')
    if ($stagePath -notlike 'frontend/outputs/apex-restore-release/*/private-stage') { throw 'Unexpected staging path' }
    & git --no-optional-locks -C $repo apply --recount "--directory=$stagePath" --check $patch
    Assert-Exit 'Staged scheduler overlay preflight'
    & git --no-optional-locks -C $repo apply --recount "--directory=$stagePath" $patch
    Assert-Exit 'Staged scheduler overlay'
    $sourceOverlay = [ordered]@{file=(Split-Path -Leaf $patch); sha256=(Get-Sha $patch)}
}
if ($WithLogoutRevocation) {
    if (!$WithBackgroundJobSwitches) { throw 'Logout release requires the background job switches' }
    $authPatch = Join-Path $PSScriptRoot 'logout-revocation.patch'
    & git --no-optional-locks -C $repo apply --recount "--directory=$stagePath" --check $authPatch
    Assert-Exit 'Staged authentication overlay preflight'
    & git --no-optional-locks -C $repo apply --recount "--directory=$stagePath" $authPatch
    Assert-Exit 'Staged authentication overlay'
    $sourceOverlay.authentication = [ordered]@{file=(Split-Path -Leaf $authPatch); sha256=(Get-Sha $authPatch)}
}
$fe = Join-Path $stage 'frontend'
if ($WithSpaRouting) {
    if (!$WithLogoutRevocation) { throw 'SPA release requires the prior reviewed overlays' }
    $spaPatch = Join-Path $PSScriptRoot 'spa-routing.patch'
    & git --no-optional-locks -C $repo apply --recount "--directory=$stagePath" --check $spaPatch
    Assert-Exit 'SPA overlay preflight'
    & git --no-optional-locks -C $repo apply --recount "--directory=$stagePath" $spaPatch
    Assert-Exit 'SPA overlay'
    $sourceOverlay.spaRouting = [ordered]@{file=(Split-Path -Leaf $spaPatch);sha256=(Get-Sha $spaPatch)}
}
$be = Join-Path $stage 'backend'
if ($WithAppraisalValidatorFix) {
    if (!$WithSpaRouting) { throw 'Validator release requires the previously verified overlays' }
    $validatorPatch = Join-Path $PSScriptRoot 'appraisal-validator-diagnostics.patch'
    & git --no-optional-locks -C $repo apply --recount "--directory=$stagePath" --check $validatorPatch
    Assert-Exit 'Validator overlay preflight'
    & git --no-optional-locks -C $repo apply --recount "--directory=$stagePath" $validatorPatch
    Assert-Exit 'Validator overlay'
    $sourceOverlay.appraisalValidator = [ordered]@{file=(Split-Path -Leaf $validatorPatch);sha256=(Get-Sha $validatorPatch)}
}
if ($WithAppraisalContract) {
    if (!$WithAppraisalValidatorFix) { throw 'Appraisal contract release requires the previously verified overlays' }
    $contractPatch = Join-Path $PSScriptRoot 'appraisal-contract.patch'
    & git --no-optional-locks -C $repo apply --recount "--directory=$stagePath" --check $contractPatch
    Assert-Exit 'Appraisal contract overlay preflight'
    & git --no-optional-locks -C $repo apply --recount "--directory=$stagePath" $contractPatch
    Assert-Exit 'Appraisal contract overlay'
    $sourceOverlay.appraisalContract = [ordered]@{file=(Split-Path -Leaf $contractPatch);sha256=(Get-Sha $contractPatch);templateVersion='appraisal-v2'}
    $parity = @()
    $overlayFiles = @('background-job-switches.patch','logout-revocation.patch','spa-routing.patch',
        'appraisal-validator-diagnostics.patch','appraisal-contract.patch')
    $paths = @($overlayFiles | ForEach-Object { Get-Content -LiteralPath (Join-Path $PSScriptRoot $_) } |
        Where-Object { $_ -match '^\+\+\+ b/(backend/src/(?:main|test)/java/[A-Za-z0-9_/]+\.java)$' } |
        ForEach-Object { $_.Substring(6) } | Sort-Object -Unique)
    foreach ($path in $paths) {
        $mainText = [IO.File]::ReadAllText((Join-Path $repo $path)).Replace("`r`n","`n")
        $stageText = [IO.File]::ReadAllText((Join-Path $stage $path)).Replace("`r`n","`n")
        if ($mainText -cne $stageText) { throw "Approved main-source/staged-source mismatch: $path" }
        $parity += [ordered]@{path=$path;sha256=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($mainText))).ToLowerInvariant()}
    }
    if ($parity.Count -lt 18) { throw 'Approved source/test parity inventory incomplete' }
    $sourceOverlay.mainSourceParity = $parity
}
$resources = Join-Path $be 'src/main/resources'
$web = Join-Path $fe 'dist/frontend/browser'

$environment = @'
export const environment = {
  production: true,
  apiBaseUrl: '/api',
  authBaseUrl: '/auth',
  googleMaps: { apiKey: '', libraries: [], version: 'weekly' },
};
'@
New-Item -ItemType Directory -Path (Join-Path $fe 'src/environments') -Force | Out-Null
Set-Content -LiteralPath (Join-Path $fe 'src/environments/environment.uat.ts') -Value $environment -Encoding utf8
Set-Content -LiteralPath (Join-Path $fe 'src/environments/environment.ts') -Value "export { environment } from './environment.uat';" -Encoding utf8

$configPath = Join-Path $resources 'application.yml'
$config = Get-Content -LiteralPath $configPath -Raw
$config = Replace-StagedLine $config '      ddl-auto: update' '      ddl-auto: validate'
if ($config -notmatch '(?m)^  flyway:\r?\n    enabled: false\r?$' -or $config -match '(?m)^training:') {
    throw 'Flyway or training defaults changed; review the release recipe'
}
$config = Replace-StagedLine $config '  api-key: ${GEMINI_API_KEY}' '  api-key: ${GEMINI_API_KEY:}'
$config = Replace-StagedLine $config '  base-url: ${GEMINI_BASE_URL:https://generativelanguage.googleapis.com/v1beta}' '  base-url: ${GEMINI_BASE_URL:http://127.0.0.1:9}'
$config += "`ntraining:`n  schema-patches:`n    enabled: false`n"
if ($WithLogoutRevocation) {
    $config = Replace-StagedLine $config '    me.paulschwarz.springdotenv: DEBUG' ("    me.paulschwarz.springdotenv: OFF`n" +
        "    com.tbm.careerpathlearning.aspect.LoggingAspect: OFF`n    org.hibernate.orm.jdbc.bind: OFF")
    $config = Replace-StagedLine $config '      mail.debug: true' '      mail.debug: false'
    $config = Replace-StagedLine $config '    org.springframework.boot.context.config: DEBUG' '    org.springframework.boot.context.config: INFO'
}
Set-Content -LiteralPath $configPath -Value $config -Encoding utf8 -NoNewline

$pom = Join-Path $be 'pom.xml'
$xml = [Xml.Linq.XDocument]::Load($pom, [Xml.Linq.LoadOptions]::PreserveWhitespace)
$xmlns = $xml.Root.Name.NamespaceName
$profiles = $xml.Root.Element([Xml.Linq.XName]::Get('profiles', $xmlns))
if (!$profiles -or @($profiles.Elements() | Where-Object Value -match '^restore-only-rehearsal').Count) {
    throw 'Maven profiles changed; review the release recipe'
}
foreach ($rel in $rules.Exclusions) {
    if (!(Test-Path -LiteralPath (Join-Path $resources $rel) -PathType Leaf)) { throw "Missing migration resource: $rel" }
}
$excludes = ($rules.Exclusions | ForEach-Object { '<exclude>' + [Security.SecurityElement]::Escape($_) + '</exclude>' }) -join ''
$profile = [Xml.Linq.XElement]::Parse(@"
<profile xmlns="$xmlns">
    <id>restore-only-rehearsal</id>
    <build>
        <finalName>apex-restore-only-rehearsal</finalName>
        <resources>
            <resource>
                <directory>`$`{project.basedir}/src/main/resources</directory>
                <filtering>false</filtering>
                <excludes>$excludes</excludes>
            </resource>
        </resources>
    </build>
</profile>
"@)
$profiles.AddFirst($profile)
$xml.Save($pom, ([Xml.Linq.SaveOptions]::DisableFormatting -bor [Xml.Linq.SaveOptions]::OmitDuplicateNamespaces))
$testEvidence = $null
Push-Location $be
try {
    $mvnVersion = @( & .\mvnw.cmd --offline --version | Select-String 'Apache Maven' | ForEach-Object { $_.Line })[0]
    Assert-Exit 'Maven version'
    Invoke-Logged '.\mvnw.cmd' @('--offline','--batch-mode','-Prestore-only-rehearsal','validate') 'maven-validate.log'
    if ($WithBackgroundJobSwitches) {
        Write-Output 'Running focused job and patch-runner regression tests in the stage'
        $suites = @('BackgroundJobSwitchesTest','AnnualKpiReviewPeriodSchedulerSwitchTest','KpiNotificationSchedulerTest',
            'DailyTrainingJobsTest','SchemaPatchRunnerTest')
        $testArgs = @('--offline','--batch-mode','-Prestore-only-rehearsal',
            '-Dlogging.level.com.tbm.careerpathlearning.aspect.LoggingAspect=OFF')
        Invoke-Logged '.\mvnw.cmd' ($testArgs + @("-Dtest=$($suites -join ',')",'test')) 'maven-job-tests.log'
        if ($WithLogoutRevocation) {
            $authSuites = @('AuthIntegrationTest','AuthControllerTest','StaffRefreshTokenServiceTest')
            # The test profile supplies H2. All other placeholders are local/dummy values.
            $testArgs += @('-Dspring.datasource.url=jdbc:h2:mem:apex_test;MODE=PostgreSQL;DATABASE_TO_LOWER=TRUE;DEFAULT_NULL_ORDERING=HIGH;DB_CLOSE_DELAY=-1',
                '-DMAIL_HOST=127.0.0.1','-DMAIL_PORT=9','-DMAIL_USERNAME=unused','-DMAIL_PASSWORD=unused','-DMAIL_STARTTLS=false',
                '-DMAIL_FROM_NO_REPLY=rehearsal@example.test','-DFRONTEND_ORIGIN=http://127.0.0.1:4200','-DAPP_NAME=APEX Integration Test',
                '-DJWT_SECRET=local-only-test-signing-key-not-a-deployment-secret-0123456789',
                '-DFILE_UPLOAD_DIR=target/test-uploads','-DTEMPLATE_DIR=data-upload-template/','-Dapex.scheduling.enabled=false',
                '-Dannual-kpi.notification-scheduler.enabled=false','-Dtraining.workflow-scheduler.enabled=false','-Devaluation.cycle-scheduler.enabled=false')
            Invoke-Logged '.\mvnw.cmd' ($testArgs + @("-Dtest=$($authSuites -join ',')",'test')) 'maven-auth-tests.log'
            $suites += $authSuites
        }
        if ($WithAppraisalValidatorFix) {
            $validatorSuites = @('AppraisalInsightTemplateTest','GeminiClientAppraisalResponseTest',
                'SyntheticAppraisalInsightServiceTest','EmployeeAppraisalInsightServiceTest',
                'EmployeeInsightSubmissionServiceTest','AppraisalInsightControllerTest','EmployeeAppraisalInsightControllerTest')
            if ($WithAppraisalContract) {
                $validatorSuites += @('AppraisalInsightContractTest','EmployeeInsightEvidenceServiceTest','EmployeeInsightAccessTest')
            }
            $safeAiArgs = @('-Dgemini.api-key=offline-test-not-a-provider-key','-Dgemini.base-url=http://127.0.0.1:9',
                '-DGEMINI_API_KEY=offline-test-not-a-provider-key','-DGEMINI_BASE_URL=http://127.0.0.1:9')
            Invoke-Logged '.\mvnw.cmd' ($testArgs + $safeAiArgs + @("-Dtest=$($validatorSuites -join ',')",'test')) 'maven-validator-tests.log'
            $suites += $validatorSuites
        }
        $reports = @(Get-ChildItem -LiteralPath 'target/surefire-reports' -Filter 'TEST-*.xml')
        $testRows = @(foreach ($report in $reports) {
            $suite = ([xml](Get-Content -LiteralPath $report.FullName -Raw)).testsuite
            [pscustomobject]@{suite=$suite.name; tests=[int]$suite.tests; failures=[int]$suite.failures; errors=[int]$suite.errors; skipped=[int]$suite.skipped}
        })
        if ($testRows.Count -ne $suites.Count -or @($testRows | Where-Object { $_.failures -or $_.errors -or $_.skipped }).Count) {
            throw 'Focused scheduler and patch-runner test records did not match expectations'
        }
        $testEvidence = [ordered]@{tests=($testRows | Measure-Object tests -Sum).Sum; failures=0; errors=0; skipped=0; suites=$testRows}
        $testEvidence | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $logs 'job-regression-verification.json') -Encoding utf8
    }
} finally { Pop-Location }
$sanitised = @(Protect-TemplateExamples (Join-Path $resources 'data-upload-template') $rules.Templates)
Write-Output 'Verified staged template edits; building Angular'
Push-Location $fe
try {
    Invoke-Logged 'npm.cmd' @('ci','--prefer-offline','--no-audit','--no-fund') 'npm-ci.log'
    Invoke-Logged 'npm.cmd' @('run','build','--','--configuration=uat') 'angular-build.log'
} finally { Pop-Location }

if (!(Test-Path -LiteralPath (Join-Path $web 'index.html') -PathType Leaf)) { throw 'Missing Angular browser build' }
$static = Join-Path $resources 'static'
if (Test-Path -LiteralPath $static) { throw 'Tracked backend now contains a static directory; review required' }
Copy-Item -LiteralPath $web -Destination $static -Recurse -Force
Write-Output 'Building restore-only backend JAR (tests skipped)'
Push-Location $be
try {
    $packagingGoals = if ($WithBackgroundJobSwitches) { @('package','-DskipTests') } else { @('clean','package','-DskipTests') }
    Invoke-Logged '.\mvnw.cmd' (@('--offline','--batch-mode','-Prestore-only-rehearsal',"-Dproject.build.outputTimestamp=$commitTime") + $packagingGoals) 'maven-package.log'
} finally { Pop-Location }

$jar = Join-Path $be 'target/apex-restore-only-rehearsal.jar'
Write-Output 'Inspecting the finished JAR'
$inspectionJson = & (Join-Path $PSScriptRoot 'Inspect-RestoreOnlyJar.ps1') -Jar $jar -StageResources $resources -AngularBrowser $web -RequireAppraisalContract:$WithAppraisalContract
$inspectionJson | Set-Content -LiteralPath (Join-Path $logs 'jar-inspection.json') -Encoding utf8
$audit = $inspectionJson | ConvertFrom-Json
foreach ($name in 'ExcludedMigrationsPresent','AngularHashMismatches','StagedResourceHashMismatches','UnexpectedAppEntries',
    'SuspiciousNames','DuplicateEntries','MissingRequiredEntries','TemplateMismatches','SignatureFindings') {
    if ($audit.$name.Count) { throw "Release held: $name (see jar-inspection.json)" }
}
if (!$audit.BootLauncher -or !$audit.FlywayDisabled -or !$audit.TrainingPatchesDisabled -or !$audit.HibernateValidate -or
        !$audit.GeminiKeyExternal -or !$audit.GeminiLoopbackDefault -or !$audit.ConfigPlaceholdersPreserved -or
        $audit.AngularEntriesInJar -ne $audit.AngularFilesOnDisk -or $audit.Templates.Count -ne 9 -or
        @($audit.Templates | Where-Object { $_.UnexpectedParts.Count }).Count) {
    throw 'Release held: packaged safeguards or required resources do not match'
}
if ($WithBackgroundJobSwitches -and @($audit.BackgroundJobSwitches.PSObject.Properties | Where-Object { !$_.Value }).Count) {
    throw 'Release held: a scheduler switch is missing from the compiled classes'
}
if ($WithAppraisalContract -and !$audit.AppraisalContractVerified) { throw 'Release held: new appraisal contract classes/version missing' }
foreach ($p in $immutable.Keys) { if ((Get-Sha $p) -ne $immutable[$p]) { throw 'An original file changed during packaging' } }

$release = Join-Path $run 'release'
New-Item -ItemType Directory -Path $release | Out-Null
$package = Join-Path $release $audit.Jar
Copy-Item -LiteralPath $jar -Destination $package
if ((Get-Sha $package) -ne $audit.SHA256) { throw 'Published artifact hash mismatch' }
$recipeHashes = [ordered]@{}
Get-ChildItem -LiteralPath $PSScriptRoot -File | Where-Object Extension -in '.ps1','.psd1','.patch' | Sort-Object Name | ForEach-Object {
    $recipeHashes[$_.Name] = Get-Sha $_.FullName
}
$packageJson = Get-Content -LiteralPath (Join-Path $fe 'package-lock.json') -Raw | ConvertFrom-Json -AsHashtable
$manifest = [ordered]@{
    format = 'apex-restore-only-release/v1'
    recipeVersion = $rules.RecipeVersion
    recipeSha256 = $recipeHashes
    state = 'BUILT_STATIC_AUDIT_PASSED_PHASE_3_PENDING'
    builtAtUtc = [DateTime]::UtcNow.ToString('o')
    sourceRevision = $commit
    sourceOverlay = $sourceOverlay
    focusedRegression = $testEvidence
    mavenOutputTimestamp = $commitTime
    tools = [ordered]@{
        git = (& git --version); powershell = $PSVersionTable.PSVersion.ToString(); node = $nodeVersion; npm = $npmVersion
        java = $javaVersion; maven = $mvnVersion; postgres = $pgVersion
        angular = $packageJson.packages['node_modules/@angular/core'].version; springBoot = '3.5.0'
    }
    dataset = [ordered]@{included=$false; name='stakeholder-baseline.dump'; sha256=$immutable[$dump]; archiveSha256=$immutable[$archive]; flywayBaseline=26; lastFlywayVersion=56; lastTrainingPatch='P005'}
    artifact = [ordered]@{file=$audit.Jar; location="outputs/apex-restore-release/$RunId/release/$($audit.Jar)"; sha256=$audit.SHA256; bytes=$audit.Bytes}
    excludedResourcePaths = $rules.Exclusions
    sanitisedTemplates = $sanitised
    runtime = [ordered]@{flyway=$false; automaticTrainingPatches=$false; hibernateDdlAuto='validate'; appProfile='uat'; mapsKeyIncluded=$false; ai='external properties and secret; optional; no provider calls verified'; templateDirectory='data-upload-template/'; credentialTraceLoggingDisabled=[bool]$WithLogoutRevocation}
    inspection = $audit
    limitations = @('Not a fresh install or upgrade artifact', 'Run only against the approved isolated fictional restore', 'Packaging verification only; startup and HTTPS have not run', 'No live AI or permissions test', 'No P006-P012 applied', 'No production migration approval')
}
$manifest | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath (Join-Path $release 'release-manifest.json') -Encoding utf8
Write-Output "Artifact: $package"
Write-Output "SHA-256: $($audit.SHA256)"
