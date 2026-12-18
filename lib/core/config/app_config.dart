/// Central app configuration. Every app-wide value lives here so no widget
/// carries a literal that belongs to the app's identity.
class AppConfig {
  AppConfig._();

  static const String packageName = 'com.roidnet.mileagetracker';
  static const String packageSuffix = 'mileagetracker';
  static const String appNameEn = 'Mileage Tracker: Trip Log';
  static const String appNameAr = 'مسجل المسافات: سجل الرحلات';
  static const String appNameTr = 'Kilometre Takip: Yol Defteri';
  static const String appNameDe = 'Fahrtenbuch & Kilometer';
  static const String developerName = 'RoidNet';

  /// The app stores everything on the phone and asks for no account, so there
  /// is no privacy policy URL, no analytics and no crash reporter.
  static const bool worksOffline = true;

  /// Rates are reviewed by hand against the tax authority's own page. This is
  /// the date the table in this build was last read, not the date the law
  /// changed.
  static const String ratesReviewedOn = '2026-12-18';
}
