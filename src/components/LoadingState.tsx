import React from 'react';
import { AlertCircle } from 'lucide-react';
import { motion } from 'motion/react';

type Props = {
  message?: string;
  /** عند وجودها تُعرض كشاشة خطأ بدل المؤشر */
  error?: string | null;
  fullPage?: boolean;
  /** إصدار فاتح (راكب) */
  variant?: 'light' | 'dark';
};

/**
 * حالة تحميل / خطأ موحّدة للواجهات — تبعد الشعور بـ«التطبيق التجريبي».
 */
export default function LoadingState({
  message = 'جاري التحميل...',
  error,
  fullPage = true,
  variant = 'light',
}: Props) {
  const isDark = variant === 'dark';
  const shell = fullPage
    ? `min-h-dvh flex flex-col items-center justify-center px-6 ${
        isDark
          ? 'bg-[#0a0a0a] text-white'
          : 'bg-gradient-to-b from-slate-50 via-white to-slate-100 text-gray-900'
      }`
    : `flex flex-col items-center justify-center py-12 ${isDark ? 'text-white' : ''}`;

  if (error) {
    return (
      <div className={shell} dir="rtl" role="alert">
        <div
          className={`max-w-md w-full rounded-3xl p-8 text-center border shadow-xl ${
            isDark
              ? 'bg-gray-900 border-red-500/30 text-white'
              : 'bg-white border-red-100 text-gray-900'
          }`}
        >
          <AlertCircle
            className={`w-14 h-14 mx-auto mb-4 ${isDark ? 'text-red-400' : 'text-red-500'}`}
            strokeWidth={1.5}
          />
          <p className="font-black text-lg mb-2">تعذّر إكمال الطلب</p>
          <p className={`text-sm leading-relaxed ${isDark ? 'text-gray-400' : 'text-gray-600'}`}>
            {error}
          </p>
        </div>
      </div>
    );
  }

  return (
    <div className={shell} dir="rtl">
      <motion.div
        className={`relative w-16 h-16 mb-8 ${isDark ? 'text-[#1e3a8a]' : 'text-primary'}`}
        initial={{ opacity: 0.6, scale: 0.96 }}
        animate={{ opacity: 1, scale: 1 }}
        transition={{ duration: 0.35 }}
      >
        <div
          className={`absolute inset-0 rounded-full border-4 border-current opacity-20`}
          aria-hidden
        />
        <div
          className="absolute inset-0 rounded-full border-4 border-transparent border-t-current animate-spin"
          style={{ animationDuration: '0.85s' }}
        />
      </motion.div>
      <p
        className={`text-sm font-bold tracking-tight ${
          isDark ? 'text-gray-400' : 'text-gray-600'
        }`}
      >
        {message}
      </p>
    </div>
  );
}
