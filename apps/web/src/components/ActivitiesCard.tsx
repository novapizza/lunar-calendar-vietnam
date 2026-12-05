import {
  Heart, Hammer, Store, Scissors, Plane, GraduationCap, Briefcase, Handshake, Stethoscope, BedDouble, Flame, Sprout,
  Sparkles, CalendarCheck, type LucideIcon,
} from 'lucide-react';
import { ACTIVITIES } from '../services/lunarService';
import type { LunarInfo } from '../types';

/** The icon of each activity key of shared/data/calendar.json (also Tìm ngày tốt's choices). */
export const ACTIVITY_ICONS: Readonly<Record<string, LucideIcon>> = {
  wedding: Heart,
  moving: Hammer,
  opening: Store,
  haircut: Scissors,
  travel: Plane,
  school: GraduationCap,
  office: Briefcase,
  meeting: Handshake,
  medical: Stethoscope,
  bed: BedDouble,
  worship: Flame,
  planting: Sprout,
};

/**
 * "Việc nên làm": the activities that suit the day only (user, 2026-12-05: the unsuitable ones are
 * not listed), and the Trừ day's note. Shared by the Today page and the Calendar's selected-day panel.
 */
export function ActivitiesCard({ info }: { info: LunarInfo }) {
  const suits = ACTIVITIES.filter(a => info.activities.includes(a.key));
  return (
    <section className="card p-4">
      <h2 className="section-label mb-3">Việc nên làm</h2>
      {suits.length > 0 ? (
        <ul className="flex flex-col gap-2">
          {suits.map(({ key, label }) => {
            const Icon = ACTIVITY_ICONS[key] ?? CalendarCheck;
            return (
              <li key={key} className="flex items-center gap-3">
                <div className="w-9 h-9 shrink-0 rounded-xl flex items-center justify-center bg-good-soft text-good">
                  <Icon size={17} />
                </div>
                <span className="flex-1 text-sm font-semibold text-fg">{label}</span>
              </li>
            );
          })}
        </ul>
      ) : (
        <p className="text-sm text-fg-2">Ngày này không hợp việc nào trong danh sách.</p>
      )}
      {info.truc === 'Trừ' && (
        <p className="mt-3 flex gap-2 rounded-xl bg-surface-2 p-3 text-xs text-fg-2 leading-relaxed">
          <Sparkles size={14} className="shrink-0 mt-0.5 text-gold" />
          Ngày Trừ: tốt để dọn dẹp, chữa bệnh, giải toả mâu thuẫn.
        </p>
      )}
    </section>
  );
}
