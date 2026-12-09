-- =====================================================================
-- Datos de referencia (van en migración para que existan en todos los entornos).
-- Datos de demo para desarrollo: supabase/seed.sql
-- =====================================================================

insert into public.categories (household_id, slug, name, kind, icon, color, sort_order) values
  (null, 'alimentacion',    'Alimentación',    'expense',  'restaurant',       '#F97316', 10),
  (null, 'supermercado',    'Supermercado',    'expense',  'shopping_cart',    '#EAB308', 20),
  (null, 'vivienda',        'Vivienda',        'expense',  'home',             '#8B5CF6', 30),
  (null, 'servicios',       'Servicios',       'expense',  'bolt',             '#6366F1', 40),
  (null, 'transporte',      'Transporte',      'expense',  'directions_car',   '#0EA5E9', 50),
  (null, 'salud',           'Salud',           'expense',  'favorite',         '#EF4444', 60),
  (null, 'educacion',       'Educación',       'expense',  'school',           '#14B8A6', 70),
  (null, 'entretenimiento', 'Entretenimiento', 'expense',  'movie',            '#EC4899', 80),
  (null, 'compras',         'Compras',         'expense',  'shopping_bag',     '#F59E0B', 90),
  (null, 'viajes',          'Viajes',          'expense',  'flight',           '#06B6D4', 100),
  (null, 'suscripciones',   'Suscripciones',   'expense',  'autorenew',        '#A855F7', 110),
  (null, 'otros',           'Otros',           'expense',  'more_horiz',       '#94A3B8', 120),
  (null, 'ingresos',        'Ingresos',        'income',   'payments',         '#10B981', 200),
  (null, 'transferencias',  'Transferencias',  'transfer', 'swap_horiz',       '#A1A1AA', 300)
on conflict do nothing;

insert into public.institutions (id, name, color) values
  ('bbva',        'BBVA México',      '#004481'),
  ('banorte',     'Banorte',          '#EB0029'),
  ('santander',   'Santander',        '#EC0000'),
  ('banamex',     'Banamex',          '#056DAE'),
  ('hsbc',        'HSBC',             '#DB0011'),
  ('nu',          'Nu México',        '#820AD1'),
  ('amex',        'American Express', '#006FCF'),
  ('mercadopago', 'Mercado Pago',     '#00B1EA'),
  ('hey',         'Hey Banco',        '#111111'),
  ('other',       'Otro banco',       '#71717A')
on conflict (id) do nothing;
