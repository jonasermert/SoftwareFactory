const browsers = ['chromium', 'firefox', 'webkit'];

/// The software-rendered Firefox journey includes a second authenticated
/// profile, incremental reports and the narrow operations dialog.
Duration planningBudget(String engine) =>
    Duration(minutes: engine == 'firefox' ? 11 : 4);
