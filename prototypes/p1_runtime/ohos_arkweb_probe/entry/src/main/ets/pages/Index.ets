import { webview } from '@kit.ArkWeb';

// P1 feasibility probe only. Production code must gate remote debugging to debug builds.
@Entry
@Component
struct Index {
  private controller: webview.WebviewController = new webview.WebviewController();

  aboutToAppear(): void {
    try {
      webview.WebviewController.setWebDebuggingAccess(true);
    } catch (error) {
      // The probe page exposes the failure marker through its visible status if debugging is unavailable.
    }
  }

  build(): void {
    Column() {
      Web({ src: $rawfile('probe.html'), controller: this.controller })
        .javaScriptAccess(true)
        .domStorageAccess(true)
        .fileAccess(false)
        .width('100%')
        .height('100%')
    }
    .width('100%')
    .height('100%')
  }
}
