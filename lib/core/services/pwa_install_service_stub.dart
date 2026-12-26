/// Native / non-web stub: install-shortcut button is never shown on
/// Android or iOS native apps.
abstract final class PwaInstallService {
  static bool get shouldShowInstallButton => false;
  static bool get canPromptInstall => false;
  static bool get isIosSafari => false;

  static Future<bool> promptInstall() async => false;
}
