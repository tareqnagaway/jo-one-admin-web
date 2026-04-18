import React, { useState } from 'react';
import { motion, AnimatePresence } from 'motion/react';
import {
  Car,
  Sparkles,
  Gift,
  Lock,
  UtensilsCrossed,
  Package,
  Receipt,
  Truck,
  ShoppingBag,
  Coffee,
  Fuel,
  Film,
  Home,
  Plane,
  Building2,
  Landmark,
  PartyPopper,
  BookOpen,
  HeartPulse,
  Crown,
  Zap,
  LayoutGrid,
} from 'lucide-react';
import type { LucideIcon } from 'lucide-react';
import { cn } from '../lib/utils';

const PRIMARY = '#1e3a8a';

/** 19 خدمة قادمة — أيقونات داخل «صندوق مفاجأة» بثيم JO ONE */
const COMING_SOON: { id: string; nameAr: string; Icon: LucideIcon }[] = [
  { id: 'food', nameAr: 'توصيل طعام', Icon: UtensilsCrossed },
  { id: 'parcel', nameAr: 'شحن وطرود', Icon: Package },
  { id: 'bills', nameAr: 'فواتير ودفع', Icon: Receipt },
  { id: 'heavy', nameAr: 'نقل ثقيل', Icon: Truck },
  { id: 'shop', nameAr: 'تسوق', Icon: ShoppingBag },
  { id: 'coffee', nameAr: 'قهوة ومشروبات', Icon: Coffee },
  { id: 'fuel', nameAr: 'وقود للمركبة', Icon: Fuel },
  { id: 'gifts', nameAr: 'هدايا', Icon: Gift },
  { id: 'cinema', nameAr: 'ترفيه وسينما', Icon: Film },
  { id: 'homecare', nameAr: 'منزل وصيانة', Icon: Home },
  { id: 'travel', nameAr: 'سفر وسياحة', Icon: Plane },
  { id: 'hotels', nameAr: 'فنادق', Icon: Building2 },
  { id: 'culture', nameAr: 'فعاليات وثقافة', Icon: Landmark },
  { id: 'events', nameAr: 'مناسبات', Icon: PartyPopper },
  { id: 'edu', nameAr: 'تعليم', Icon: BookOpen },
  { id: 'health', nameAr: 'رعاية صحية', Icon: HeartPulse },
  { id: 'vip', nameAr: 'خدمات VIP', Icon: Crown },
  { id: 'swift', nameAr: 'توصيل سريع', Icon: Zap },
  { id: 'more', nameAr: 'المزيد قريباً', Icon: LayoutGrid },
];

function MysteryBox({
  nameAr,
  Icon,
  index,
  onPeek,
}: {
  nameAr: string;
  Icon: LucideIcon;
  index: number;
  onPeek: () => void;
}) {
  const [pressed, setPressed] = useState(false);

  return (
    <motion.button
      type="button"
      aria-label={`${nameAr} — قريباً`}
      onClick={(e) => {
        e.preventDefault();
        onPeek();
      }}
      initial={{ opacity: 0, y: 12 }}
      animate={{ opacity: 1, y: 0 }}
      transition={{ delay: index * 0.03, type: 'spring', stiffness: 260, damping: 22 }}
      whileTap={{ scale: 0.96 }}
      onPointerDown={() => setPressed(true)}
      onPointerUp={() => setPressed(false)}
      onPointerLeave={() => setPressed(false)}
      className={cn(
        'relative flex flex-col items-center gap-2 rounded-[1.35rem] p-2 pt-3 w-full max-w-[88px] mx-auto',
        'bg-gradient-to-b from-white to-slate-50/90 shadow-md border border-[#1e3a8a]/10',
        'ring-1 ring-[#C5A059]/25 overflow-hidden group cursor-not-allowed select-none'
      )}
      style={{
        boxShadow: pressed
          ? '0 8px 24px rgba(30,58,138,0.12)'
          : '0 10px 28px rgba(30,58,138,0.14), 0 0 0 1px rgba(197,160,89,0.2)',
      }}
    >
      {/* إطار صندوق مفاجأة */}
      <div
        className="absolute inset-x-0 top-0 h-1.5 bg-gradient-to-l from-[#C5A059] via-[#e8d5a3] to-[#1e3a8a] opacity-90"
        aria-hidden
      />
      <div className="relative w-[52px] h-[52px] rounded-2xl flex items-center justify-center bg-gradient-to-br from-[#1e3a8a]/[0.07] to-[#C5A059]/[0.12] border border-white shadow-inner">
        <div
          className="absolute inset-0 rounded-2xl opacity-[0.15] bg-[repeating-linear-gradient(45deg,transparent,transparent 4px,rgba(30,58,138,0.08)_4px,rgba(30,58,138,0.08)_8px)]"
          aria-hidden
        />
        <Icon
          className="relative text-[#1e3a8a] opacity-85 group-hover:opacity-100 transition-opacity"
          size={26}
          strokeWidth={2}
        />
        <div
          className="absolute -bottom-0.5 -right-0.5 w-6 h-6 rounded-full bg-[#C5A059] flex items-center justify-center shadow-md border border-white/90"
          aria-hidden
        >
          <Gift size={12} className="text-white" strokeWidth={2.5} />
        </div>
      </div>
      <span className="text-[9px] font-black text-center leading-tight text-[#1e3a8a]/85 px-0.5 line-clamp-2 min-h-[2.25rem] flex items-center justify-center">
        {nameAr}
      </span>
      <span
        className="text-[8px] font-bold uppercase tracking-wider text-[#C5A059]"
        style={{ fontVariantNumeric: 'tabular-nums' }}
      >
        قريباً
      </span>
      <Lock
        className="absolute top-1.5 left-1.5 w-3 h-3 text-slate-300/90"
        aria-hidden
      />
    </motion.button>
  );
}

export default function ServiceGrid({
  onSelectService,
}: {
  onSelectService: (id: string) => void;
}) {
  const [toast, setToast] = useState<string | null>(null);

  const showSoon = () => {
    setToast('هذه الخدمة ضمن صندوق المفاجآت — قريباً على JO ONE');
    window.setTimeout(() => setToast(null), 2800);
  };

  return (
    <div className="flex flex-col gap-5 p-5 pb-8" dir="rtl">
      {/* تاكسي — الخدمة النشطة */}
      <motion.button
        type="button"
        layout
        onClick={() => onSelectService('taxi')}
        className={cn(
          'w-full flex items-center gap-4 p-4 rounded-[2rem] text-right',
          'bg-gradient-to-tr from-[#1e3a8a] via-[#243d8f] to-[#1e3a8a]',
          'shadow-xl shadow-[#1e3a8a]/35 border-2 border-[#C5A059]/50',
          'active:scale-[0.99] transition-transform'
        )}
      >
        <div className="w-14 h-14 rounded-2xl bg-white/15 flex items-center justify-center text-[#C5A059] ring-2 ring-[#C5A059]/40">
          <Car size={32} strokeWidth={2.2} />
        </div>
        <div className="flex-1 min-w-0">
          <span className="block text-xl font-black text-white tracking-tight">
            تاكسي وتوصيل
          </span>
          <span className="text-white/75 text-xs font-bold">
            اطلب رحلتك الآن — جاهز للانطلاق
          </span>
        </div>
        <Sparkles className="text-[#C5A059] shrink-0 animate-pulse" size={26} />
      </motion.button>

      {/* عنوان صندوق المفاجآت */}
      <div className="flex items-center justify-between gap-2 px-1">
        <div className="h-px flex-1 bg-gradient-to-l from-transparent via-[#C5A059]/50 to-[#1e3a8a]/30" />
        <div className="flex items-center gap-2 text-[#1e3a8a]">
          <Gift size={18} className="text-[#C5A059]" />
          <span className="text-sm font-black">صندوق المفاجآت — 19 خدمة قريباً</span>
        </div>
        <div className="h-px flex-1 bg-gradient-to-r from-transparent via-[#C5A059]/50 to-[#1e3a8a]/30" />
      </div>

      <div className="grid grid-cols-3 sm:grid-cols-4 gap-x-2 gap-y-5">
        {COMING_SOON.map((service, i) => (
          <MysteryBox
            key={service.id}
            nameAr={service.nameAr}
            Icon={service.Icon}
            index={i}
            onPeek={showSoon}
          />
        ))}
      </div>

      <p className="text-center text-[11px] font-semibold text-slate-500 leading-relaxed px-2">
        الخدمات التالية ستُفتح تدريجياً — تابعنا للمفاجآت بأسلوب{' '}
        <span style={{ color: PRIMARY }} className="font-black">
          JO ONE
        </span>
        .
      </p>

      <AnimatePresence>
        {toast ? (
          <motion.div
            initial={{ opacity: 0, y: 10 }}
            animate={{ opacity: 1, y: 0 }}
            exit={{ opacity: 0 }}
            className="fixed bottom-28 left-1/2 -translate-x-1/2 z-[6000] max-w-[min(92vw,380px)] rounded-2xl px-4 py-3 text-center text-sm font-bold text-white shadow-2xl border border-white/20"
            style={{
              background: `linear-gradient(135deg, ${PRIMARY}, #0f172a)`,
            }}
          >
            {toast}
          </motion.div>
        ) : null}
      </AnimatePresence>
    </div>
  );
}
