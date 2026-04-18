import React, { useEffect } from 'react';
import { useAuth } from './contexts/AuthContext';
import AuthScreen from './screens/AuthScreen';
import AdminDashboard from './screens/AdminDashboard';
import logoWhite from './assets/logo-white.png';
import { ErrorBoundary } from './components/ErrorBoundary';
import { isAdminUser } from './utils/adminAccess';
import { ShieldAlert } from 'lucide-react';

async function unregisterServiceWorker() {
  if ('serviceWorker' in navigator) {
    const registrations = await navigator.serviceWorker.getRegistrations();
    for (const registration of registrations) {
      await registration.unregister();
    }
  }
}

export default function App() {
  useEffect(() => {
    void unregisterServiceWorker();
    if ('caches' in window) {
      caches.keys().then((names) => {
        names.forEach((name) => {
          void caches.delete(name);
        });
      });
    }
  }, []);

  return (
    <ErrorBoundary>
      <AppContent />
    </ErrorBoundary>
  );
}

function AppContent() {
  const { user, profile, isLoading } = useAuth();
  const allowed = isAdminUser(user?.email, profile?.role);

  if (isLoading && !user) {
    return (
      <div
        className="min-h-dvh flex flex-col items-center justify-center bg-[#1e3a8a] gap-5 px-6"
        dir="rtl"
      >
        <img src={logoWhite} alt="JO ONE Admin" className="w-28 drop-shadow-lg animate-pulse" />
        <div
          className="h-10 w-10 rounded-full border-4 border-white/20 border-t-white animate-spin"
          style={{ animationDuration: '0.85s' }}
          aria-hidden
        />
        <p className="text-sm font-bold text-white/90">جاري التحميل...</p>
      </div>
    );
  }

  if (!user) {
    return <AuthScreen />;
  }

  if (!allowed) {
    return (
      <div
        className="min-h-dvh flex flex-col items-center justify-center bg-slate-900 text-white px-6 text-center gap-4"
        dir="rtl"
      >
        <ShieldAlert className="w-16 h-16 text-amber-400" />
        <h1 className="text-xl font-black">صلاحية غير كافية</h1>
        <p className="text-white/75 max-w-md leading-relaxed">
          هذه الواجهة مخصّصة لفريق الإدارة فقط. تأكد أن بريدك مضاف في VITE_ADMIN_EMAILS أو أن دورك في
          قاعدة البيانات <span className="font-mono">admin</span>.
        </p>
      </div>
    );
  }

  return <AdminDashboard />;
}
