-- Datos de desarrollo local (supabase db reset). Nunca se cargan en staging/prod.
-- Usuarios demo: se crean desde la app (fase 2) para pasar por Auth real.
insert into public.fx_rates (rate_date, base, quote, rate, source)
select d::date, 'USD'::public.currency_code, 'MXN'::public.currency_code, round((18.20 + (random() - 0.5) * 0.4)::numeric, 4), 'seed'
  from generate_series(current_date - 90, current_date, interval '1 day') d
union all
select d::date, 'EUR'::public.currency_code, 'MXN'::public.currency_code, round((19.70 + (random() - 0.5) * 0.4)::numeric, 4), 'seed'
  from generate_series(current_date - 90, current_date, interval '1 day') d
on conflict do nothing;
