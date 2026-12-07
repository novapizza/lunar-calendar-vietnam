import { useEffect, useState } from 'react';
import { Download, ExternalLink, X } from 'lucide-react';
import { isAndroid, OPEN_APP_URL } from '../lib/androidApp';
import { APP_STORE_URL, isIos } from '../lib/iosApp';
import {
  canPromptInstall,
  isStandalone,
  onInstallAvailabilityChange,
  promptInstall,
} from '../lib/pwa';
import { AppLogo } from './AppLogo';

const DISMISS_KEY = 'installBannerDismissedAt';
/** The native apps' banner has its own key: closing the old PWA banner does not hide it. */
const APP_DISMISS_KEY = 'appBannerDismissedAt';
const DISMISS_DAYS = 30;

function recentlyDismissed(key: string): boolean {
  try {
    const at = Number(localStorage.getItem(key));
    return at > 0 && Date.now() - at < DISMISS_DAYS * 86_400_000;
  } catch {
    return false;
  }
}

type Platform = 'android' | 'ios' | 'other';

function platform(): Platform {
  if (isAndroid()) return 'android';
  if (isIos()) return 'ios';
  return 'other';
}

/** The store app offered on each phone platform. */
const NATIVE_APP = {
  android: {
    title: 'Lịch Âm đã có app Android',
    detail: 'Có widget, nhắc sự kiện. Chưa cài sẽ mở CH Play.',
    href: OPEN_APP_URL,
    action: 'Mở app',
  },
  ios: {
    title: 'Lịch Âm đã có app iPhone',
    detail: 'Có widget, nhắc sự kiện. Miễn phí, dùng cả trên iPad.',
    href: APP_STORE_URL,
    action: 'App Store',
  },
} as const;

/**
 * Invites the user to install the app.
 * - Android: the Android app instead of the PWA (user, 2026-11-25): "Mở app" opens it, or its
 *   Google Play page when it is not installed (lib/androidApp). Shown in the installed PWA too.
 * - iOS (any browser): the iOS app's App Store page instead of "Add to Home Screen"
 *   (user, 2026-12-07; lib/iosApp). Shown in the installed PWA too.
 * - Chrome / Edge on a computer: one-tap PWA install button.
 * Hidden when already installed, or for 30 days after the user closes it.
 */
export function InstallBanner() {
  const [canInstall, setCanInstall] = useState(canPromptInstall);
  const [os] = useState(platform);
  const key = os === 'other' ? DISMISS_KEY : APP_DISMISS_KEY;
  const [dismissed, setDismissed] = useState(() => recentlyDismissed(key));

  useEffect(() => onInstallAvailabilityChange(() => setCanInstall(canPromptInstall())), []);

  const dismiss = () => {
    setDismissed(true);
    try { localStorage.setItem(key, String(Date.now())); } catch { /* storage blocked */ }
  };
  if (dismissed) return null;

  if (os !== 'other') {
    const app = NATIVE_APP[os];
    return (
      <div className="card col-span-full flex items-center gap-3 p-3 pl-3.5">
        <AppLogo className="w-10 h-10 rounded-xl shrink-0" />
        <div className="flex-1 min-w-0">
          <div className="text-sm font-bold text-fg">{app.title}</div>
          <div className="text-xs text-fg-2 leading-snug mt-0.5">{app.detail}</div>
        </div>
        <a href={app.href} className="btn-primary shrink-0 px-3 py-2 text-xs">
          <ExternalLink size={14} /> {app.action}
        </a>
        <button
          onClick={dismiss}
          aria-label="Đóng"
          className="icon-btn shrink-0 w-8 h-8 -mr-1 text-fg-3"
        >
          <X size={16} />
        </button>
      </div>
    );
  }

  if (isStandalone() || !canInstall) return null;

  return (
    <div className="card col-span-full flex items-center gap-3 p-3 pl-3.5">
      <AppLogo className="w-10 h-10 rounded-xl shrink-0" />
      <div className="flex-1 min-w-0">
        <div className="text-sm font-bold text-fg">Cài Lịch Âm lên màn hình chính</div>
        <div className="text-xs text-fg-2 mt-0.5">Mở nhanh, dùng được cả khi không có mạng</div>
      </div>
      <button
        onClick={async () => { if (await promptInstall()) dismiss(); }}
        className="btn-primary shrink-0 px-3 py-2 text-xs"
      >
        <Download size={14} /> Cài đặt
      </button>
      <button
        onClick={dismiss}
        aria-label="Đóng"
        className="icon-btn shrink-0 w-8 h-8 -mr-1 text-fg-3"
      >
        <X size={16} />
      </button>
    </div>
  );
}
