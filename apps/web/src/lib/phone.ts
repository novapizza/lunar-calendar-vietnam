import { isAndroid } from './androidApp';
import { isIos } from './iosApp';

export type Phone = 'android' | 'ios' | null;

/** The phone platform that has a store app, or null (computers and everything else). */
export function phonePlatform(): Phone {
  if (isAndroid()) return 'android';
  if (isIos()) return 'ios';
  return null;
}
