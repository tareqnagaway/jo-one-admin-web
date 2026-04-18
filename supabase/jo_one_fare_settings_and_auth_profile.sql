-- =============================================================================
-- JO ONE — تسعيرة أجرة (نهار/ليل) + ربط حساب جديد بـ profiles تلقائياً
-- شغّلها في SQL Editor بعد jo_one_consolidated.sql
-- التسعيرة تقريبية للتطبيق؛ عدّلها من لوحة الأدمن أو يدوياً هنا.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1) جدول إعدادات الأجرة (صف واحد id=1)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.fare_settings (
  id smallint PRIMARY KEY DEFAULT 1 CHECK (id = 1),
  currency text NOT NULL DEFAULT 'JOD',
  day_opening_fare numeric(12, 3) NOT NULL DEFAULT 0.350,
  day_price_per_km numeric(12, 3) NOT NULL DEFAULT 0.450,
  night_opening_fare numeric(12, 3) NOT NULL DEFAULT 0.400,
  night_price_per_km numeric(12, 3) NOT NULL DEFAULT 0.500,
  night_start_hour smallint NOT NULL DEFAULT 22 CHECK (night_start_hour BETWEEN 0 AND 23),
  night_end_hour smallint NOT NULL DEFAULT 5 CHECK (night_end_hour BETWEEN 0 AND 23),
  updated_at timestamptz NOT NULL DEFAULT now()
);

INSERT INTO public.fare_settings (id) VALUES (1)
ON CONFLICT (id) DO NOTHING;

DROP TRIGGER IF EXISTS trg_fare_settings_updated_at ON public.fare_settings;
CREATE TRIGGER trg_fare_settings_updated_at
  BEFORE UPDATE ON public.fare_settings
  FOR EACH ROW EXECUTE FUNCTION public.jo_one_update_updated_at();

ALTER TABLE public.fare_settings ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "p_fare_settings_select_all" ON public.fare_settings;
CREATE POLICY "p_fare_settings_select_all"
  ON public.fare_settings FOR SELECT
  USING (true);

DROP POLICY IF EXISTS "p_fare_settings_write_admin" ON public.fare_settings;
CREATE POLICY "p_fare_settings_write_admin"
  ON public.fare_settings FOR ALL
  USING (public.jo_one_is_admin())
  WITH CHECK (public.jo_one_is_admin());

-- -----------------------------------------------------------------------------
-- 2) عند تسجيل مستخدم جديد (Google / Apple / هاتف / إيميل): إنشاء صف profiles
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.jo_one_handle_new_user()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  INSERT INTO public.profiles (id, email, role, full_name)
  VALUES (
    NEW.id,
    COALESCE(NEW.email, ''),
    'passenger',
    COALESCE(
      NEW.raw_user_meta_data ->> 'full_name',
      NEW.raw_user_meta_data ->> 'name',
      NEW.raw_user_meta_data ->> 'given_name',
      ''
    )
  )
  ON CONFLICT (id) DO UPDATE
  SET
    email = COALESCE(EXCLUDED.email, public.profiles.email),
    full_name = CASE
      WHEN public.profiles.full_name IS NULL OR public.profiles.full_name = ''
      THEN COALESCE(EXCLUDED.full_name, public.profiles.full_name)
      ELSE public.profiles.full_name
    END,
    updated_at = now();
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_jo_one_on_auth_user_created ON auth.users;
CREATE TRIGGER trg_jo_one_on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.jo_one_handle_new_user();

NOTIFY pgrst, 'reload schema';
