/**
 * The iOS app (App Store id 6842240701, iPhone and iPad). On iOS the web offers it instead of
 * "Add to Home Screen" (user, 2026-12-07), as it offers the Android app on Android.
 *
 * The link is the App Store page, not the app's URL scheme: a web page cannot tell whether the
 * app is installed, and Safari shows an error for a scheme no app handles. The App Store page
 * itself shows "Open" when the app is installed and "Get" when it is not.
 */

export const APP_STORE_URL = 'https://apps.apple.com/vn/app/id6842240701';

/** iPhone, iPod or iPad, in any browser. iPadOS Safari reports itself as a Mac with touch. */
export function isIos(): boolean {
  return /iPad|iPhone|iPod/.test(navigator.userAgent) ||
    (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
}
