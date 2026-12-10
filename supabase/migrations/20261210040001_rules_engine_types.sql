-- =====================================================================
-- Motor de reglas financieras (1/2): tipos de alerta nuevos.
-- Va en su propia migración porque un valor nuevo de enum no se puede usar
-- en la misma transacción que lo crea.
-- =====================================================================
alter type public.alert_type add value if not exists 'spending_spike';
alter type public.alert_type add value if not exists 'custom_rule';
