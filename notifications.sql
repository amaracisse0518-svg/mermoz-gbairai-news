-- =====================================================================
--  Mermoz Gbairai News — notifications sur le téléphone
--  À coller en entier dans Supabase → SQL Editor → New query → Run
--  (après supabase.sql)
-- =====================================================================

-- Les téléphones qui ont accepté les notifications
create table if not exists public.push_subs (
  endpoint   text primary key check (char_length(endpoint) <= 1000),
  p256dh     text not null check (char_length(p256dh) <= 200),
  auth       text not null check (char_length(auth) <= 100),
  created_at timestamptz not null default now()
);
alter table public.push_subs enable row level security;
revoke all on public.push_subs from anon, authenticated;   -- personne ne lit cette table depuis le site

-- Un téléphone s'abonne
create or replace function public.push_subscribe(p_endpoint text, p_p256dh text, p_auth text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if p_endpoint !~ '^https://' then raise exception 'adresse invalide'; end if;
  if (select count(*) from push_subs) >= 20000 then raise exception 'trop d’abonnés'; end if;
  insert into push_subs (endpoint, p256dh, auth) values (p_endpoint, p_p256dh, p_auth)
  on conflict (endpoint) do update set p256dh = excluded.p256dh, auth = excluded.auth;
end $$;

-- Un téléphone se désabonne
create or replace function public.push_unsubscribe(p_endpoint text)
returns void language sql security definer set search_path = public as $$
  delete from push_subs where endpoint = p_endpoint;
$$;

grant execute on function public.push_subscribe, public.push_unsubscribe to anon, authenticated;
