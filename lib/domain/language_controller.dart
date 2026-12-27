/// Language preference (port of `LanguageController`).
/// The original app ships Thai/Japanese string resources but the controller
/// always returns English ("Only English is supported now"), so does this port.
class LanguageController {
  LanguageController._();

  static final LanguageController _instance = LanguageController._();
  static LanguageController get instance => _instance;

  static const String _defaultLanguage = 'en';

  void setLanguage(String localeString) {}

  String getLanguage() => _defaultLanguage;
}
