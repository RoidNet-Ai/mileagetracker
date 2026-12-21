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

  static const String appleAppId = '6850192155';
  static const bool worksOffline = true;

  static String get website =>
      'https://roidnet.com/?utm_source=$packageSuffix';
  static String get playStoreUrl =>
      'https://play.google.com/store/apps/details?id=$packageName&utm_source=$packageSuffix';
  static String get appStoreUrl => 'https://apps.apple.com/app/id$appleAppId';
  static String get privacyPolicyUrl =>
      'https://roidnet.com/links/app-privacy.html?utm_source=$packageSuffix';
  static String get termsOfUseUrl =>
      'https://roidnet.com/links/app-terms.html?utm_source=$packageSuffix';
  static const String supportEmail = 'info@roidnet.com';
  // Owner Syrian number; never displayed as text in the UI.
  static const String whatsappNumber = '963933025098';

  /// Contact by market: Arabic UI gets WhatsApp with the development
  /// message; other languages get support email first and WhatsApp only
  /// as a secondary app-support button in Settings.
  static String getWhatsappUrl(String languageCode) {
    final isArabic = languageCode == 'ar';
    final appName = isArabic ? appNameAr : appNameEn;
    final message = isArabic
        ? 'السلام عليكم، أنا قادم من تطبيق $appName وأرغب في الاستفسار عن خدمات تطوير التطبيقات مخصصة.'
        : 'Hello, I need help with the $appName app.';
    return 'https://wa.me/$whatsappNumber?text=${Uri.encodeComponent(message)}';
  }

  static String get supportEmailUrl =>
      'mailto:$supportEmail?subject=${Uri.encodeComponent('$appNameEn support')}';

  /// Rates are reviewed by hand against the tax authority's own page. This is
  /// the date the table in this build was last read, not the date the law
  /// changed.
  static const String ratesReviewedOn = '2026-12-18';
}
