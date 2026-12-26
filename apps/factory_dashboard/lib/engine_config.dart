/// One build switch for the native launcher, profile and dashboard controls.
/// Existing reference bundles opt out explicitly during packaging.
const useDartEngine = bool.fromEnvironment(
  'FACTORY_DART_ENGINE',
  defaultValue: true,
);
