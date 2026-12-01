-- Local development seed data. Never run against production.
--
-- Test accounts (password for all: fieldsync-dev):
--   tech.ayse@fieldsync.test     technician
--   tech.omar@fieldsync.test     technician
--   dispatch@fieldsync.test      dispatcher

-- ---------------------------------------------------------------------------
-- Auth users (profiles are created by the on_auth_user_created trigger)
-- ---------------------------------------------------------------------------

insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password,
  email_confirmed_at, raw_app_meta_data, raw_user_meta_data,
  created_at, updated_at,
  confirmation_token, recovery_token, email_change, email_change_token_new
)
select
  '00000000-0000-0000-0000-000000000000',
  u.id, 'authenticated', 'authenticated', u.email,
  extensions.crypt('fieldsync-dev', extensions.gen_salt('bf')),
  now(), '{"provider":"email","providers":["email"]}'::jsonb,
  jsonb_build_object('full_name', u.full_name),
  now(), now(), '', '', '', ''
from (values
  ('11111111-1111-1111-1111-111111111111'::uuid, 'tech.ayse@fieldsync.test', 'Ayşe Yılmaz'),
  ('22222222-2222-2222-2222-222222222222'::uuid, 'tech.omar@fieldsync.test', 'Omar Haddad'),
  ('33333333-3333-3333-3333-333333333333'::uuid, 'dispatch@fieldsync.test',  'Deniz Kaya')
) as u(id, email, full_name);

insert into auth.identities (
  id, user_id, provider_id, provider, identity_data,
  last_sign_in_at, created_at, updated_at
)
select
  gen_random_uuid(), u.id, u.id::text, 'email',
  jsonb_build_object('sub', u.id::text, 'email', u.email, 'email_verified', true),
  now(), now(), now()
from auth.users u
where u.email like '%@fieldsync.test';

update public.profiles set role = 'dispatcher'
where id = '33333333-3333-3333-3333-333333333333';

-- ---------------------------------------------------------------------------
-- Customers
-- ---------------------------------------------------------------------------

insert into public.customers (id, name, phone, email, address, latitude, longitude) values
  ('a0000000-0000-0000-0000-000000000001', 'Kuzey Market A.Ş.',   '+90 212 555 01 01', 'teknik@kuzeymarket.test', 'Bağdat Cad. No:120, Kadıköy, İstanbul', 40.9637, 29.0632),
  ('a0000000-0000-0000-0000-000000000002', 'Ege Lojistik',        '+90 232 555 02 02', 'bakim@egelojistik.test',  'Atatürk Organize Sanayi, Çiğli, İzmir',  38.4920, 27.0480),
  ('a0000000-0000-0000-0000-000000000003', 'Al Noor Clinic',      '+971 4 555 0303',  'facility@alnoor.test',    'Al Wasl Rd 45, Dubai',                   25.1975, 55.2402),
  ('a0000000-0000-0000-0000-000000000004', 'Northwind Offices',   '+44 20 5550 0404',  'ops@northwind.test',      '12 King Street, London',                 51.5079, -0.1350);

-- ---------------------------------------------------------------------------
-- Work orders
-- ---------------------------------------------------------------------------

insert into public.work_orders (
  id, number, customer_id, assigned_to, title, description,
  priority, status, scheduled_start, scheduled_end
) values
  ('b0000000-0000-0000-0000-000000000001', 'WO-1001', 'a0000000-0000-0000-0000-000000000001',
   '11111111-1111-1111-1111-111111111111', 'Soğutucu dolap arızası',
   'Şarküteri reyonundaki dikey soğutucu 8°C üzerine çıkıyor. Kompresör ve termostat kontrolü.',
   'urgent', 'assigned', date_trunc('day', now()) + interval '9 hours',  date_trunc('day', now()) + interval '11 hours'),
  ('b0000000-0000-0000-0000-000000000002', 'WO-1002', 'a0000000-0000-0000-0000-000000000002',
   '11111111-1111-1111-1111-111111111111', 'Forklift şarj istasyonu periyodik bakım',
   'Üç adet şarj istasyonunun yıllık bakımı ve bağlantı kontrolü.',
   'normal', 'assigned', date_trunc('day', now()) + interval '13 hours', date_trunc('day', now()) + interval '15 hours'),
  ('b0000000-0000-0000-0000-000000000003', 'WO-1003', 'a0000000-0000-0000-0000-000000000004',
   '11111111-1111-1111-1111-111111111111', 'HVAC filter replacement',
   'Replace filters on floors 2 and 3, record pressure readings.',
   'low', 'assigned', date_trunc('day', now()) + interval '1 day 10 hours', date_trunc('day', now()) + interval '1 day 12 hours'),
  ('b0000000-0000-0000-0000-000000000004', 'WO-1004', 'a0000000-0000-0000-0000-000000000003',
   '22222222-2222-2222-2222-222222222222', 'صيانة مولد الطوارئ',
   'فحص المولد الاحتياطي وتشغيل اختبار تحت الحمل لمدة 30 دقيقة.',
   'high', 'assigned', date_trunc('day', now()) + interval '8 hours', date_trunc('day', now()) + interval '10 hours');

-- ---------------------------------------------------------------------------
-- Checklists
-- ---------------------------------------------------------------------------

insert into public.checklist_items (work_order_id, label, position) values
  ('b0000000-0000-0000-0000-000000000001', 'İç sıcaklığı ölç ve kaydet', 0),
  ('b0000000-0000-0000-0000-000000000001', 'Kondenser serpantinini temizle', 1),
  ('b0000000-0000-0000-0000-000000000001', 'Termostat kalibrasyonunu kontrol et', 2),
  ('b0000000-0000-0000-0000-000000000001', 'Kapı contalarını kontrol et', 3),
  ('b0000000-0000-0000-0000-000000000002', 'Kablo ve soket bağlantılarını kontrol et', 0),
  ('b0000000-0000-0000-0000-000000000002', 'Topraklama ölçümü yap', 1),
  ('b0000000-0000-0000-0000-000000000002', 'Şarj döngüsünü test et', 2),
  ('b0000000-0000-0000-0000-000000000003', 'Replace filters on floor 2', 0),
  ('b0000000-0000-0000-0000-000000000003', 'Replace filters on floor 3', 1),
  ('b0000000-0000-0000-0000-000000000003', 'Record differential pressure', 2),
  ('b0000000-0000-0000-0000-000000000004', 'فحص مستوى الزيت والوقود', 0),
  ('b0000000-0000-0000-0000-000000000004', 'اختبار التشغيل تحت الحمل', 1),
  ('b0000000-0000-0000-0000-000000000004', 'تسجيل قراءات الجهد والتردد', 2);

-- Generated work order numbers continue after the demo ones.
select setval('public.work_order_number_seq', 1004);
