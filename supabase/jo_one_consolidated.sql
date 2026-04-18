-- =============================================================================
-- JO ONE — مخطط موحّد (Supabase PostgreSQL)
-- يستبدل السكربتات المتكررة/المتضاربة: تعريف واحد لكل جدول + RLS + سياسات السائقين
-- آخر تحديث: 2026-04-18
-- =============================================================================
-- طريقة التشغيل: SQL Editor في Supabase → لصق الملف كاملاً → Run
-- قبل التشغيل: خذ نسخة احتياطية (Backup) من المشروع.
-- =============================================================================

CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- -----------------------------------------------------------------------------
-- 0) حفظ أدوار الأدمن الحالية (بدون افتراض أعمدة قد لا تكون موجودة)
-- -----------------------------------------------------------------------------
CREATE TEMP TABLE IF NOT EXISTS _jo_one_temp_admins AS
SELECT id, email, role
FROM public.profiles
WHERE role = 'admin' OR email = 'azrtareq@gmail.com';

-- -----------------------------------------------------------------------------
-- 1) profiles — أعمدة أساسية
-- -----------------------------------------------------------------------------
ALTER TABLE public.profiles ADD COLUMN IF NOT EXISTS role text DEFAULT 'passenger';
ALTER TABLE public.profiles ADD COLUMN IF NOT EXISTS is_blocked boolean DEFAULT false;
ALTER TABLE public.profiles ADD COLUMN IF NOT EXISTS is_banned boolean DEFAULT false;
ALTER TABLE public.profiles ADD COLUMN IF NOT EXISTS is_active boolean DEFAULT true;
ALTER TABLE public.profiles ADD COLUMN IF NOT EXISTS loyalty_points integer DEFAULT 0;
ALTER TABLE public.profiles ADD COLUMN IF NOT EXISTS wallet_balance numeric(12,3) DEFAULT 0;
ALTER TABLE public.profiles ADD COLUMN IF NOT EXISTS full_name text;
ALTER TABLE public.profiles ADD COLUMN IF NOT EXISTS email text;
ALTER TABLE public.profiles ADD COLUMN IF NOT EXISTS profile_image text;
ALTER TABLE public.profiles ADD COLUMN IF NOT EXISTS created_at timestamptz DEFAULT now();
ALTER TABLE public.profiles ADD COLUMN IF NOT EXISTS updated_at timestamptz DEFAULT now();

ALTER TABLE public.profiles DROP CONSTRAINT IF EXISTS profiles_role_check;
ALTER TABLE public.profiles
  ADD CONSTRAINT profiles_role_check
  CHECK (role IN ('passenger', 'driver', 'admin'));

-- استعادة أدوار الأدمن
UPDATE public.profiles p
SET role = t.role
FROM _jo_one_temp_admins t
WHERE p.id = t.id AND t.role = 'admin';

UPDATE public.profiles SET role = 'admin' WHERE email = 'azrtareq@gmail.com';

-- -----------------------------------------------------------------------------
-- 2) دوال مساعدة
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.jo_one_update_updated_at()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION public.jo_one_create_wallet_on_profile()
RETURNS TRIGGER AS $$
BEGIN
  INSERT INTO public.wallets (user_id, balance)
  VALUES (NEW.id, 0)
  ON CONFLICT (user_id) DO NOTHING;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

CREATE SEQUENCE IF NOT EXISTS public.driver_number_seq START WITH 2910 INCREMENT BY 1;

CREATE OR REPLACE FUNCTION public.jo_one_assign_driver_number()
RETURNS TRIGGER AS $$
BEGIN
  IF NEW.driver_number IS NULL THEN
    NEW.driver_number := nextval('public.driver_number_seq');
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION public.jo_one_is_admin()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.profiles p
    WHERE p.id = auth.uid() AND p.role = 'admin'
  );
$$;

-- -----------------------------------------------------------------------------
-- 3) driver_details — تعريف واحد (متوافق مع تطبيق السائق)
-- إن كان الجدول قديماً، نضيف الأعمدة الناقصة فقط.
-- -----------------------------------------------------------------------------
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM information_schema.tables WHERE table_schema = 'public' AND table_name = 'driver_details') THEN
    ALTER TABLE public.driver_details ADD COLUMN IF NOT EXISTS is_active boolean NOT NULL DEFAULT false;
    ALTER TABLE public.driver_details ADD COLUMN IF NOT EXISTS is_approved boolean DEFAULT false;
    ALTER TABLE public.driver_details ADD COLUMN IF NOT EXISTS current_status text DEFAULT 'تحت المراجعة';
    ALTER TABLE public.driver_details ADD COLUMN IF NOT EXISTS updated_at timestamptz DEFAULT now();
  END IF;
END $$;

CREATE TABLE IF NOT EXISTS public.driver_details (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  driver_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  driver_number bigint UNIQUE,
  national_id text,
  phone text,
  car_plate text,
  vehicle_type text,
  license_url text,
  car_reg_url text,
  id_url text,
  criminal_url text,
  profile_photo_url text,
  is_approved boolean NOT NULL DEFAULT false,
  current_status text NOT NULL DEFAULT 'تحت المراجعة',
  is_active boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT driver_details_driver_id_key UNIQUE (driver_id),
  CONSTRAINT driver_details_status_check CHECK (
    current_status IN ('تحت المراجعة', 'نشط', 'موقوف', 'مرفوض')
  )
);

DROP TRIGGER IF EXISTS trg_assign_driver_number ON public.driver_details;
CREATE TRIGGER trg_assign_driver_number
  BEFORE INSERT ON public.driver_details
  FOR EACH ROW EXECUTE FUNCTION public.jo_one_assign_driver_number();

DROP TRIGGER IF EXISTS trg_driver_details_updated_at ON public.driver_details;
CREATE TRIGGER trg_driver_details_updated_at
  BEFORE UPDATE ON public.driver_details
  FOR EACH ROW EXECUTE FUNCTION public.jo_one_update_updated_at();

-- -----------------------------------------------------------------------------
-- 4) driver_locations
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.driver_locations (
  driver_id uuid PRIMARY KEY REFERENCES public.driver_details(driver_id) ON DELETE CASCADE,
  coords point NOT NULL,
  last_updated timestamptz NOT NULL DEFAULT now()
);

DROP TRIGGER IF EXISTS trg_driver_locations_updated_at ON public.driver_locations;
CREATE TRIGGER trg_driver_locations_updated_at
  BEFORE UPDATE ON public.driver_locations
  FOR EACH ROW EXECUTE FUNCTION public.jo_one_update_updated_at();

-- -----------------------------------------------------------------------------
-- 5) rides — مصدر واحد للحقيقة (الكود يستخدم نصوص JSON للإحداثيات)
-- أزلنا القيد الضيق على status لأن التطبيق يستخدم: arrived, picked_up, in_progress, …
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.rides (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  passenger_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  driver_id uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  passenger_name text,
  passenger_phone text,
  status text NOT NULL DEFAULT 'searching',
  pickup_address text,
  dropoff_address text,
  pickup_coords text,
  dropoff_coords text,
  fare numeric(12,3),
  distance_km numeric(12,3),
  duration_minutes integer,
  vehicle_type text,
  notes text,
  driver_rating integer,
  passenger_rating integer,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.rides DROP CONSTRAINT IF EXISTS rides_status_check;

ALTER TABLE public.rides ADD COLUMN IF NOT EXISTS passenger_name text;
ALTER TABLE public.rides ADD COLUMN IF NOT EXISTS passenger_phone text;
ALTER TABLE public.rides ADD COLUMN IF NOT EXISTS driver_rating integer;
ALTER TABLE public.rides ADD COLUMN IF NOT EXISTS passenger_rating integer;
ALTER TABLE public.rides ADD COLUMN IF NOT EXISTS passenger_id uuid REFERENCES public.profiles(id) ON DELETE CASCADE;
ALTER TABLE public.rides ADD COLUMN IF NOT EXISTS pickup_coords text;
ALTER TABLE public.rides ADD COLUMN IF NOT EXISTS dropoff_coords text;

-- إن وُجدت أعمدة point قديمة، يمكن الإبقاء عليها؛ التطبيق الحالي يكتب text.

DROP TRIGGER IF EXISTS trg_rides_updated_at ON public.rides;
CREATE TRIGGER trg_rides_updated_at
  BEFORE UPDATE ON public.rides
  FOR EACH ROW EXECUTE FUNCTION public.jo_one_update_updated_at();

-- -----------------------------------------------------------------------------
-- 6) wallets + wallet_transactions
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.wallets (
  user_id uuid PRIMARY KEY REFERENCES public.profiles(id) ON DELETE CASCADE,
  balance numeric(12,3) NOT NULL DEFAULT 0,
  updated_at timestamptz NOT NULL DEFAULT now()
);

DROP TRIGGER IF EXISTS trg_wallets_updated_at ON public.wallets;
CREATE TRIGGER trg_wallets_updated_at
  BEFORE UPDATE ON public.wallets
  FOR EACH ROW EXECUTE FUNCTION public.jo_one_update_updated_at();

DROP TRIGGER IF EXISTS trg_wallet_on_profile ON public.profiles;
CREATE TRIGGER trg_wallet_on_profile
  AFTER INSERT ON public.profiles
  FOR EACH ROW EXECUTE FUNCTION public.jo_one_create_wallet_on_profile();

CREATE TABLE IF NOT EXISTS public.wallet_transactions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  amount numeric(12,3) NOT NULL,
  type text,
  description text,
  reference_id uuid,
  created_at timestamptz NOT NULL DEFAULT now()
);

-- -----------------------------------------------------------------------------
-- 7) باقي الجداول المستخدمة في التطبيقين
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.user_addresses (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  label text NOT NULL,
  address_text text NOT NULL,
  coords point,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.coupons (
  code text PRIMARY KEY,
  discount_amount numeric(10,2) NOT NULL,
  is_active boolean NOT NULL DEFAULT true,
  expires_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.admin_content (
  key text PRIMARY KEY,
  value text NOT NULL,
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.support_tickets (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  subject text NOT NULL,
  description text,
  status text NOT NULL DEFAULT 'open' CHECK (status IN ('open', 'closed')),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.ticket_messages (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  ticket_id uuid NOT NULL REFERENCES public.support_tickets(id) ON DELETE CASCADE,
  sender_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  content text NOT NULL,
  is_admin boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now()
);

DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'notifications' AND column_name = 'read'
  ) THEN
    ALTER TABLE public.notifications RENAME COLUMN read TO is_read;
  END IF;
END $$;

CREATE TABLE IF NOT EXISTS public.notifications (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid REFERENCES public.profiles(id) ON DELETE CASCADE,
  title text DEFAULT '',
  message text,
  type text,
  is_read boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.ratings (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  passenger_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  driver_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  ride_id uuid REFERENCES public.rides(id) ON DELETE SET NULL,
  rating integer NOT NULL CHECK (rating >= 1 AND rating <= 5),
  comment text,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.banners (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  title text,
  image_url text,
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.referrals (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  referrer_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  referred_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (referred_id)
);

CREATE TABLE IF NOT EXISTS public.shifts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  driver_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  start_time timestamptz NOT NULL DEFAULT now(),
  end_time timestamptz,
  total_hours numeric(5,2)
);

-- -----------------------------------------------------------------------------
-- 8) activities — إن كان الجدول قديماً: جعله مرآة لـ rides (اختياري)
-- إن كنت تعتمد على جدول activities منفصل، أبقِه؛ وإلا يمكن حذفه لاحقاً.
-- -----------------------------------------------------------------------------
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM information_schema.tables WHERE table_schema = 'public' AND table_name = 'activities')
     AND NOT EXISTS (SELECT 1 FROM pg_views WHERE schemaname = 'public' AND viewname = 'activities') THEN
    -- لا تحذف تلقائياً؛ فقط إضافة أعمدة ناقصة
    NULL;
  END IF;
END $$;

-- -----------------------------------------------------------------------------
-- 9) فهارس
-- -----------------------------------------------------------------------------
CREATE INDEX IF NOT EXISTS idx_rides_passenger ON public.rides(passenger_id);
CREATE INDEX IF NOT EXISTS idx_rides_driver ON public.rides(driver_id);
CREATE INDEX IF NOT EXISTS idx_rides_status ON public.rides(status);
CREATE INDEX IF NOT EXISTS idx_rides_created ON public.rides(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_wallet_tx_user ON public.wallet_transactions(user_id, created_at DESC);

-- -----------------------------------------------------------------------------
-- 10) RLS — إعادة تفعيل آمن (لا تعطيل RLS في الإنتاج)
-- -----------------------------------------------------------------------------
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.driver_details ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.driver_locations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.rides ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.wallets ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.wallet_transactions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_addresses ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.coupons ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.admin_content ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.support_tickets ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.ticket_messages ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.notifications ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.ratings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.banners ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.referrals ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.shifts ENABLE ROW LEVEL SECURITY;

-- إزالة سياسات قديمة قد تتعارض (أسماء من سكربتك السابق)
DO $$
DECLARE
  r record;
BEGIN
  FOR r IN (
    SELECT policyname, tablename FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename IN (
        'profiles','driver_details','driver_locations','rides','wallets',
        'wallet_transactions','coupons','admin_content','user_addresses',
        'support_tickets','ticket_messages','notifications','ratings',
        'banners','referrals','shifts'
      )
  ) LOOP
    EXECUTE format('DROP POLICY IF EXISTS %I ON public.%I', r.policyname, r.tablename);
  END LOOP;
END $$;

-- profiles
CREATE POLICY "p_profiles_select_self_or_admin"
  ON public.profiles FOR SELECT
  USING (id = auth.uid() OR public.jo_one_is_admin());

CREATE POLICY "p_profiles_insert_self"
  ON public.profiles FOR INSERT
  WITH CHECK (id = auth.uid() OR public.jo_one_is_admin());

CREATE POLICY "p_profiles_update_self_or_admin"
  ON public.profiles FOR UPDATE
  USING (id = auth.uid() OR public.jo_one_is_admin())
  WITH CHECK (public.jo_one_is_admin() OR id = auth.uid());

-- driver_details
CREATE POLICY "p_driver_details_all"
  ON public.driver_details FOR ALL
  USING (driver_id = auth.uid() OR public.jo_one_is_admin())
  WITH CHECK (driver_id = auth.uid() OR public.jo_one_is_admin());

-- driver_locations
CREATE POLICY "p_driver_locations_self"
  ON public.driver_locations FOR ALL
  USING (driver_id = auth.uid() OR public.jo_one_is_admin())
  WITH CHECK (driver_id = auth.uid() OR public.jo_one_is_admin());

CREATE POLICY "p_driver_locations_read_passengers"
  ON public.driver_locations FOR SELECT
  USING (
    EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'passenger')
  );

-- rides
CREATE POLICY "p_rides_select"
  ON public.rides FOR SELECT
  USING (
    public.jo_one_is_admin()
    OR passenger_id = auth.uid()
    OR driver_id = auth.uid()
    OR (status = 'searching' AND driver_id IS NULL)
  );

CREATE POLICY "p_rides_insert_passenger"
  ON public.rides FOR INSERT
  WITH CHECK (passenger_id = auth.uid());

CREATE POLICY "p_rides_update_passenger"
  ON public.rides FOR UPDATE
  USING (passenger_id = auth.uid())
  WITH CHECK (passenger_id = auth.uid());

CREATE POLICY "p_rides_update_driver_assigned"
  ON public.rides FOR UPDATE
  USING (driver_id = auth.uid())
  WITH CHECK (driver_id = auth.uid());

CREATE POLICY "p_rides_claim_by_driver"
  ON public.rides FOR UPDATE
  USING (
    status = 'searching'
    AND driver_id IS NULL
    AND EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'driver')
  )
  WITH CHECK (
    driver_id = auth.uid()
    AND status = 'accepted'
  );

CREATE POLICY "p_rides_admin_all"
  ON public.rides FOR ALL
  USING (public.jo_one_is_admin())
  WITH CHECK (public.jo_one_is_admin());

-- wallets
CREATE POLICY "p_wallets_select"
  ON public.wallets FOR SELECT
  USING (user_id = auth.uid() OR public.jo_one_is_admin());

CREATE POLICY "p_wallets_update"
  ON public.wallets FOR UPDATE
  USING (user_id = auth.uid() OR public.jo_one_is_admin())
  WITH CHECK (user_id = auth.uid() OR public.jo_one_is_admin());

CREATE POLICY "p_wallets_insert"
  ON public.wallets FOR INSERT
  WITH CHECK (user_id = auth.uid() OR public.jo_one_is_admin());

-- wallet_transactions
CREATE POLICY "p_wallet_tx_select"
  ON public.wallet_transactions FOR SELECT
  USING (user_id = auth.uid() OR public.jo_one_is_admin());

CREATE POLICY "p_wallet_tx_insert_own"
  ON public.wallet_transactions FOR INSERT
  WITH CHECK (user_id = auth.uid() OR public.jo_one_is_admin());

CREATE POLICY "p_wallet_tx_admin"
  ON public.wallet_transactions FOR ALL
  USING (public.jo_one_is_admin())
  WITH CHECK (public.jo_one_is_admin());

-- coupons: القراءة للمستخدمين المسجلين؛ الكتابة للأدمن
CREATE POLICY "p_coupons_read_auth"
  ON public.coupons FOR SELECT
  USING (auth.uid() IS NOT NULL);

CREATE POLICY "p_coupons_write_admin"
  ON public.coupons FOR ALL
  USING (public.jo_one_is_admin())
  WITH CHECK (public.jo_one_is_admin());

-- admin_content
CREATE POLICY "p_admin_content_read"
  ON public.admin_content FOR SELECT
  USING (true);

CREATE POLICY "p_admin_content_write"
  ON public.admin_content FOR ALL
  USING (public.jo_one_is_admin())
  WITH CHECK (public.jo_one_is_admin());

-- user_addresses
CREATE POLICY "p_addresses_own"
  ON public.user_addresses FOR ALL
  USING (user_id = auth.uid() OR public.jo_one_is_admin())
  WITH CHECK (user_id = auth.uid() OR public.jo_one_is_admin());

-- support
CREATE POLICY "p_tickets_own"
  ON public.support_tickets FOR ALL
  USING (user_id = auth.uid() OR public.jo_one_is_admin())
  WITH CHECK (user_id = auth.uid() OR public.jo_one_is_admin());

CREATE POLICY "p_ticket_messages"
  ON public.ticket_messages FOR ALL
  USING (
    public.jo_one_is_admin()
    OR EXISTS (SELECT 1 FROM public.support_tickets t WHERE t.id = ticket_id AND t.user_id = auth.uid())
  )
  WITH CHECK (
    public.jo_one_is_admin()
    OR (
      sender_id = auth.uid()
      AND EXISTS (SELECT 1 FROM public.support_tickets t WHERE t.id = ticket_id AND t.user_id = auth.uid())
    )
  );

-- notifications
CREATE POLICY "p_notifications_read"
  ON public.notifications FOR SELECT
  USING (user_id IS NULL OR user_id = auth.uid() OR public.jo_one_is_admin());

CREATE POLICY "p_notifications_insert_admin"
  ON public.notifications FOR INSERT
  WITH CHECK (public.jo_one_is_admin());

CREATE POLICY "p_notifications_update_own"
  ON public.notifications FOR UPDATE
  USING (user_id IS NULL OR user_id = auth.uid() OR public.jo_one_is_admin());

-- ratings
CREATE POLICY "p_ratings_insert_passenger"
  ON public.ratings FOR INSERT
  WITH CHECK (passenger_id = auth.uid());

CREATE POLICY "p_ratings_select"
  ON public.ratings FOR SELECT
  USING (passenger_id = auth.uid() OR driver_id = auth.uid() OR public.jo_one_is_admin());

-- banners, referrals, shifts
CREATE POLICY "p_banners_read"
  ON public.banners FOR SELECT
  USING (auth.uid() IS NOT NULL);

CREATE POLICY "p_banners_admin"
  ON public.banners FOR ALL
  USING (public.jo_one_is_admin())
  WITH CHECK (public.jo_one_is_admin());

CREATE POLICY "p_referrals_admin"
  ON public.referrals FOR ALL
  USING (public.jo_one_is_admin())
  WITH CHECK (public.jo_one_is_admin());

CREATE POLICY "p_shifts_admin"
  ON public.shifts FOR ALL
  USING (public.jo_one_is_admin())
  WITH CHECK (public.jo_one_is_admin());

-- -----------------------------------------------------------------------------
-- 10b) إكمال صلاحيات «أدمن كامل» على التفاصيل الناقصة (حذف/تعديل إداري)
-- -----------------------------------------------------------------------------
DROP POLICY IF EXISTS "p_profiles_delete_admin" ON public.profiles;
CREATE POLICY "p_profiles_delete_admin"
  ON public.profiles FOR DELETE
  USING (public.jo_one_is_admin());

DROP POLICY IF EXISTS "p_ratings_admin_all" ON public.ratings;
CREATE POLICY "p_ratings_admin_all"
  ON public.ratings FOR ALL
  USING (public.jo_one_is_admin())
  WITH CHECK (public.jo_one_is_admin());

DROP POLICY IF EXISTS "p_notifications_delete_admin" ON public.notifications;
CREATE POLICY "p_notifications_delete_admin"
  ON public.notifications FOR DELETE
  USING (public.jo_one_is_admin());

DROP POLICY IF EXISTS "p_notifications_update_admin" ON public.notifications;
CREATE POLICY "p_notifications_update_admin"
  ON public.notifications FOR UPDATE
  USING (public.jo_one_is_admin())
  WITH CHECK (public.jo_one_is_admin());

-- -----------------------------------------------------------------------------
-- 11) Realtime
-- -----------------------------------------------------------------------------
DO $$ BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE public.rides;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE public.driver_locations;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE public.wallets;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE public.ticket_messages;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE public.notifications;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

NOTIFY pgrst, 'reload schema';

-- -----------------------------------------------------------------------------
-- 12) تحقق
-- -----------------------------------------------------------------------------
SELECT id, email, role FROM public.profiles WHERE email = 'azrtareq@gmail.com';
