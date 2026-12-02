@{
    RecipeVersion = '1.1.0'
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
    ApprovedDatasetSha256 = 'ad878797372c65337db5c4c96490958d33547bd6419f426b8e252878523d15a9'
    ApprovedArchiveSha256 = '841df9840f87b3ff16274a186f9c418bb94f41b69c0ba392f39ede70ade1d9b7'
}
