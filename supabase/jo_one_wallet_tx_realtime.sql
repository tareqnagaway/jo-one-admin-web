-- نفّذ مرة واحدة في SQL Editor في Supabase حتى تُحدَّث قائمة الحركات فوراً في الواجهة.
-- إن ظهر خطأ أن الجدول مضاف مسبقاً، تجاهل الرسالة.

ALTER PUBLICATION supabase_realtime ADD TABLE public.wallet_transactions;

NOTIFY pgrst, 'reload schema';
