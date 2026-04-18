import React, { useState, useEffect, useCallback } from 'react';
import {
  ArrowLeft,
  Wallet as WalletIcon,
  ArrowDownCircle,
  ArrowUpCircle,
} from 'lucide-react';
import { PayPalButtons } from '@paypal/react-paypal-js';
import { useAuth } from '../contexts/AuthContext';
import { supabase } from '../services/supabase';

export default function WalletScreen({ onBack }: { onBack: () => void }) {
  const { wallet, user, refreshProfile } = useAuth();
  const [isCapturing, setIsCapturing] = useState(false);
  const [topupAmount, setTopupAmount] = useState('10');
  const [transactions, setTransactions] = useState<any[]>([]);
  const [isLoadingHistory, setIsLoadingHistory] = useState(true);

  const loadTransactions = useCallback(async () => {
    if (!user) return;
    const { data } = await supabase
      .from('wallet_transactions')
      .select('*')
      .eq('user_id', user.id)
      .order('created_at', { ascending: false })
      .limit(50);
    if (data) setTransactions(data);
    setIsLoadingHistory(false);
  }, [user]);

  useEffect(() => {
    void loadTransactions();
  }, [loadTransactions]);

  useEffect(() => {
    if (!user) return;
    const ch = supabase
      .channel(`wallet_tx_live_${user.id}`)
      .on(
        'postgres_changes',
        {
          event: 'INSERT',
          schema: 'public',
          table: 'wallet_transactions',
          filter: `user_id=eq.${user.id}`,
        },
        (payload) => {
          const row = payload.new as Record<string, unknown>;
          setTransactions((prev) => [row, ...prev]);
        }
      )
      .subscribe();
    return () => {
      void supabase.removeChannel(ch);
    };
  }, [user]);

  const handleTopUpValidation = () => {
    const n = parseFloat(topupAmount);
    if (!user || !topupAmount || Number.isNaN(n) || n <= 0) {
      alert('الرجاء إدخال مبلغ صحيح أكبر من 0');
      return false;
    }
    return true;
  };

  return (
    <div className="fixed inset-0 z-50 bg-gray-50 flex flex-col" dir="rtl">
      <div className="bg-[#1E3A8A] p-6 pb-8 text-white rounded-b-[2rem] shadow-lg relative z-10">
        <button
          onClick={onBack}
          className="mb-4 bg-white/10 p-2 rounded-full hover:bg-white/20 transition"
        >
          <ArrowLeft size={24} className="transform rotate-180" />
        </button>
        <h1 className="text-2xl font-black">المحفظة</h1>
        <p className="text-blue-100 mt-1 opacity-90 text-sm">
          شحن حقيقي عبر PayPal — يُودَع لك بالدينار بعد التقاط الدفع (USD→JOD)
        </p>
      </div>

      <div className="flex-1 overflow-y-auto p-6 space-y-6 -mt-4 relative z-0">
        <div className="bg-white p-6 rounded-3xl text-center shadow-lg border border-gray-100 flex flex-col items-center">
          <div className="w-16 h-16 bg-blue-50 rounded-2xl flex items-center justify-center mb-4">
            <WalletIcon size={32} className="text-[#1E3A8A]" />
          </div>
          <p className="text-gray-500 font-bold uppercase tracking-widest text-xs mb-1">
            الرصيد الحالي
          </p>
          <div className="flex items-baseline gap-1 text-[#1E3A8A]">
            <h2 className="text-4xl font-black">
              {wallet?.balance != null
                ? Number(wallet.balance).toFixed(3)
                : '0.000'}
            </h2>
            <span className="font-bold">JOD</span>
          </div>
          <p className="text-[11px] text-gray-400 mt-2 max-w-xs leading-relaxed">
            تدفع بالدولار على PayPal؛ الخادم يحوّل إلى دينار ويحدّث الرصيد فوراً (يمكن ضبط
            السعر في PAYPAL_USD_TO_JOD على الخادم).
          </p>
        </div>

        <div className="bg-white p-6 rounded-3xl shadow-lg border border-gray-100 space-y-4">
          <h3 className="font-bold text-gray-800">شحن الرصيد (PayPal)</h3>
          <p className="text-xs text-gray-500 leading-relaxed">
            أدخل المبلغ بالدولار (US$) ثم أكمل الدفع؛ الخادم يلتقط المبلغ، يحوّله لدينار، ويسجّل
            حركة واحدة — والواجهة تتحدّث مباشرة.
          </p>
          <div className="flex flex-col gap-4">
            <input
              type="number"
              step="0.01"
              min="0.01"
              className="w-full bg-gray-50 p-4 rounded-xl border border-gray-200 outline-none focus:border-[#1E3A8A] text-left font-bold"
              placeholder="المبلغ (USD)"
              value={topupAmount}
              onChange={(e) => setTopupAmount(e.target.value)}
              disabled={isCapturing}
            />

            <div className="w-full min-h-[48px] relative z-0" dir="ltr">
              <PayPalButtons
                style={{
                  layout: 'vertical',
                  color: 'gold',
                  shape: 'rect',
                  label: 'pay',
                  height: 48,
                }}
                disabled={isCapturing}
                createOrder={(_data, actions) => {
                  if (!handleTopUpValidation()) {
                    throw new Error('Invalid amount');
                  }
                  const val = parseFloat(topupAmount).toFixed(2);
                  return actions.order.create({
                    intent: 'CAPTURE',
                    purchase_units: [
                      {
                        amount: {
                          currency_code: 'USD',
                          value: val,
                        },
                        description: 'JO ONE wallet top-up',
                      },
                    ],
                  });
                }}
                onApprove={async (data) => {
                  if (!user?.id) return;
                  setIsCapturing(true);
                  try {
                    const response = await fetch('/api/capture-paypal-order', {
                      method: 'POST',
                      headers: { 'Content-Type': 'application/json' },
                      body: JSON.stringify({
                        orderID: data.orderID,
                        userId: user.id,
                      }),
                    });

                    const result = await response.json();

                    if (!response.ok || result.status !== 'success') {
                      throw new Error(result.error || 'Capture failed');
                    }

                    await refreshProfile();
                    await loadTransactions();
                    setTopupAmount('10');
                  } catch (e) {
                    console.error(e);
                    alert(
                      'تعذر إتمام العملية. إذا خُصم المبلغ من PayPal ولم يظهر الرصيد، تواصل مع الدعم مع رقم العملية.'
                    );
                  } finally {
                    setIsCapturing(false);
                  }
                }}
                onError={(err) => {
                  console.error('PayPal Error:', err);
                }}
              />
            </div>
          </div>
        </div>

        <div className="pb-8">
          <h3 className="font-bold text-gray-800 mb-4 px-2">الحركات</h3>
          {isLoadingHistory ? (
            <div className="text-center p-8 text-gray-400">
              جاري تحميل الحركات...
            </div>
          ) : transactions.length === 0 ? (
            <div className="text-center p-8 text-gray-400 font-bold bg-white rounded-3xl border border-gray-100">
              لا توجد حركات بعد
            </div>
          ) : (
            <div className="space-y-3">
              {transactions.map((tx) => (
                <div
                  key={tx.id}
                  className="bg-white p-4 rounded-2xl shadow-sm border border-gray-100 flex items-center justify-between gap-2"
                >
                  <div className="flex items-center gap-3 min-w-0">
                    <div
                      className={`w-10 h-10 rounded-full flex items-center justify-center shrink-0 ${
                        tx.type === 'إيداع'
                          ? 'bg-green-50 text-green-600'
                          : 'bg-red-50 text-red-600'
                      }`}
                    >
                      {tx.type === 'إيداع' ? (
                        <ArrowDownCircle size={20} />
                      ) : (
                        <ArrowUpCircle size={20} />
                      )}
                    </div>
                    <div className="min-w-0">
                      <div className="font-bold text-gray-800 text-sm truncate">
                        {tx.description || tx.type}
                      </div>
                      <div className="text-[10px] text-gray-400">
                        {tx.created_at
                          ? new Date(tx.created_at).toLocaleString('ar-JO')
                          : ''}
                      </div>
                    </div>
                  </div>
                  <div
                    className={`font-black shrink-0 ${
                      tx.type === 'إيداع' ? 'text-green-600' : 'text-gray-800'
                    }`}
                  >
                    {tx.type === 'إيداع' ? '+' : ''}
                    {Number(tx.amount).toFixed(3)} JOD
                  </div>
                </div>
              ))}
            </div>
          )}
        </div>
      </div>
    </div>
  );
}
