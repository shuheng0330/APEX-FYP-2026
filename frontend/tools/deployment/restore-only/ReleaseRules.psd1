@{
    RecipeVersion = '2.0.0'
    PermanentTools = @(
        'Build-RestoreOnlyRelease.ps1'
        'ReleaseRules.psd1'
        'Protect-TemplateExamples.ps1'
        'Inspect-RestoreOnlyJar.ps1'
        'README.md'
    )
    SourceInputs = @(
        'frontend/angular.json','frontend/package.json','frontend/package-lock.json'
        'frontend/tsconfig.json','frontend/tsconfig.app.json','frontend/tsconfig.spec.json'
        'frontend/src','frontend/public','backend/pom.xml','backend/.mvn','backend/mvnw.cmd','backend/src'
    )
    Exclusions = @(
        'db/migration/V10__clean_database.sql'
        'db/migration/V21__seed_test_data.sql'
        'db/migration/V22__seed_historical_evaluation_data.sql'
        'db/migration/V24__fix_evaluation_cycle_created_by.sql'
    )
    Templates = @{
        'CareerPathwayAssignmentUploadTemplate.xlsx' = 2
        'RoleAssignmentUploadTemplate.xlsx' = 3
        'StaffAccountUploadTemplate.xlsx' = 3
    }
    ExpectedTemplateCount = 9
    ApprovedDatasetSha256 = 'ad878797372c65337db5c4c96490958d33547bd6419f426b8e252878523d15a9'
    ApprovedArchiveSha256 = '841df9840f87b3ff16274a186f9c418bb94f41b69c0ba392f39ede70ade1d9b7'
    BackendJobSuites = @(
        'BackgroundJobSwitchesTest','AnnualKpiReviewPeriodSchedulerSwitchTest'
        'KpiNotificationSchedulerTest','DailyTrainingJobsTest','SchemaPatchRunnerTest'
    )
    BackendApplicationSuites = @(
        'AuthIntegrationTest','AuthControllerTest','StaffRefreshTokenServiceTest'
        'AppraisalInsightTemplateTest','GeminiClientAppraisalResponseTest','SyntheticAppraisalInsightServiceTest'
        'EmployeeAppraisalInsightServiceTest','EmployeeInsightSubmissionServiceTest'
        'AppraisalInsightControllerTest','EmployeeAppraisalInsightControllerTest'
        'AppraisalInsightContractTest','EmployeeInsightEvidenceServiceTest','EmployeeInsightAccessTest'
    )
    FrontendSpecs = @(
        'src/app/components/review-period-picker/review-period-picker.component.spec.ts'
        'src/app/components/side-menu/side-menu.component.spec.ts'
        'src/app/pages/sop/course-picker-dropdown.spec.ts'
        'src/app/pages/annual-appraisal/annual-appraisals.component.spec.ts'
        'src/app/pages/attitude-configuration/attitude-configuration.component.spec.ts'
        'src/app/pages/kpi-assessment/attitude-assessment-reviews.component.spec.ts'
        'src/app/pages/kpi-assessment/kpi-assessment-reviews.component.spec.ts'
        'src/app/pages/kpi-assessment/my-assessments.component.spec.ts'
        'src/app/pages/kpi-plan/company-kpi-plan.component.spec.ts'
        'src/app/pages/kpi-plan/department-kpi-plan.component.spec.ts'
        'src/app/pages/kpi-plan/kpi-assistance.component.spec.ts'
        'src/app/pages/kpi-plan/kpi-central-results.component.spec.ts'
        'src/app/pages/kpi-plan/kpi-revisions.component.spec.ts'
        'src/app/pages/kpi-plan/my-kpi-plan.component.spec.ts'
        'src/app/pages/kpi-plan/team-reviews.component.spec.ts'
        'src/app/pages/organisation-performance/organisation-performance.component.spec.ts'
        'src/app/pages/staff-performance/staff-performance.component.spec.ts'
        'src/app/pages/team-performance/team-performance.component.spec.ts'
    )
    # These unchanged generated specs fail before and after branding: TestBed lacks HttpClient providers.
    # They are outside this focused gate, not expected-failure exceptions. Including any of them must fail.
    KnownFrontendFailures = @(
        'src/app/pages/login-page/login/login.component.spec.ts'
        'src/app/pages/login-page/first-time-login/first-time-login.component.spec.ts'
        'src/app/pages/login-page/forgot-password/forgot-password.component.spec.ts'
        'src/app/pages/login-page/reset-password/reset-password.component.spec.ts'
        'src/app/components/mobile-header/mobile-header.component.spec.ts'
    )
}
