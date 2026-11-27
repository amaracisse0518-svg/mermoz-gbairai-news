-- =====================================================================
--  Mermoz Gbairai News — base de données Supabase
--  À coller en entier dans Supabase → SQL Editor → New query → Run
-- =====================================================================

create extension if not exists pgcrypto with schema extensions;

-- 1. Les gbairais --------------------------------------------------------
create table if not exists public.gbairais (
  id          uuid primary key default gen_random_uuid(),
  pseudo      text not null check (char_length(pseudo) between 1 and 24),
  body        text not null check (char_length(body) between 1 and 600),
  bg          text not null default 'bleu',
  created_at  timestamptz not null default now(),
  r_fire      int not null default 0,
  r_lol       int not null default 0,
  r_wow       int not null default 0,
  r_love      int not null default 0,
  reports     int not null default 0,
  hidden      boolean not null default false,
  delete_hash text not null,   -- empreinte du jeton de suppression gardé par l'auteur
  fp          text not null    -- identifiant aléatoire de l'appareil (anti-spam), jamais affiché
);
create index if not exists gbairais_created_idx on public.gbairais (created_at desc);

create table if not exists public.reports (
  gbairai_id uuid references public.gbairais(id) on delete cascade,
  fp         text not null,
  created_at timestamptz not null default now(),
  primary key (gbairai_id, fp)
);

-- L'administrateur : UN SEUL compte possible
create table if not exists public.moderators (
  user_id uuid primary key references auth.users(id) on delete cascade
);
alter table public.moderators add column if not exists solo boolean not null default true check (solo);
create unique index if not exists moderators_un_seul on public.moderators (solo);

-- État de la plateforme : open (ouverte), readonly (publications en pause), closed (fermée)
create table if not exists public.settings (
  id         int primary key default 1 check (id = 1),
  mode       text not null default 'open' check (mode in ('open','readonly','closed')),
  message    text not null default '' check (char_length(message) <= 200),
  updated_at timestamptz not null default now()
);
insert into public.settings (id) values (1) on conflict do nothing;

-- Téléphones bloqués par la modération
create table if not exists public.bans (
  fp         text primary key,
  created_at timestamptz not null default now()
);

-- 2. Sécurité (Row Level Security) ------------------------------------
alter table public.gbairais   enable row level security;
alter table public.reports    enable row level security;
alter table public.moderators enable row level security;
alter table public.settings   enable row level security;
alter table public.bans       enable row level security;

create or replace function public.is_moderator() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.moderators where user_id = auth.uid());
$$;

-- Le public ne voit que les gbairais visibles de moins de 24 h
drop policy if exists "lecture publique" on public.gbairais;
create policy "lecture publique" on public.gbairais for select
  using ( (not hidden and created_at > now() - interval '24 hours'
            and (select mode from public.settings where id = 1) <> 'closed')
          or public.is_moderator() );

drop policy if exists "lecture réglages" on public.settings;
create policy "lecture réglages" on public.settings for select using (true);
drop policy if exists "modération réglages" on public.settings;
create policy "modération réglages" on public.settings for update
  using (public.is_moderator()) with check (public.is_moderator());

-- Seuls les modérateurs modifient ou suppriment directement
drop policy if exists "modération maj" on public.gbairais;
create policy "modération maj" on public.gbairais for update
  using (public.is_moderator()) with check (public.is_moderator());
drop policy if exists "modération suppr" on public.gbairais;
create policy "modération suppr" on public.gbairais for delete using (public.is_moderator());

-- Colonnes visibles : jamais delete_hash ni fp
revoke all on public.gbairais from anon, authenticated;
grant select (id, pseudo, body, bg, created_at, r_fire, r_lol, r_wow, r_love, reports, hidden) on public.gbairais to anon, authenticated;
grant update (hidden, reports) on public.gbairais to authenticated;
grant delete on public.gbairais to authenticated;
revoke all on public.reports, public.moderators, public.bans, public.settings from anon, authenticated;
grant select (id, mode, message, updated_at) on public.settings to anon, authenticated;
grant update (mode, message, updated_at) on public.settings to authenticated;

-- 3. Actions publiques (fonctions sécurisées) ---------------------------
create or replace function public.publish_gbairai(p_pseudo text, p_body text, p_bg text, p_hash text, p_fp text)
returns uuid language plpgsql security definer set search_path = public as $$
declare new_id uuid;
begin
  if (select mode from settings where id = 1) <> 'open' then
    raise exception 'publications en pause';
  end if;
  if exists (select 1 from bans where fp = p_fp) then
    raise exception 'appareil bloqué';
  end if;
  if (select count(*) from gbairais where fp = p_fp and created_at > now() - interval '10 minutes') >= 5 then
    raise exception 'trop de gbairais, rate limit';
  end if;
  if p_bg not in ('nuit','bleu','ciel','ocean','violet','menthe','soleil','craie') then p_bg := 'bleu'; end if;
  insert into gbairais (pseudo, body, bg, delete_hash, fp)
  values (left(trim(p_pseudo), 24), trim(p_body), p_bg, p_hash, left(p_fp, 80))
  returning id into new_id;
  return new_id;
end $$;

create or replace function public.react_gbairai(p_id uuid, p_kind text)
returns void language sql security definer set search_path = public as $$
  update gbairais set
    r_fire = r_fire + (p_kind = 'fire')::int,
    r_lol  = r_lol  + (p_kind = 'lol')::int,
    r_wow  = r_wow  + (p_kind = 'wow')::int,
    r_love = r_love + (p_kind = 'love')::int
  where id = p_id and not hidden and created_at > now() - interval '24 hours'
    and (select mode from settings where id = 1) <> 'closed';
$$;

-- Signaler = prévenir l'administrateur (rien n'est masqué automatiquement : c'est lui qui décide)
create or replace function public.report_gbairai(p_id uuid, p_fp text)
returns int language plpgsql security definer set search_path = public as $$
declare n int;
begin
  insert into reports (gbairai_id, fp) values (p_id, left(p_fp, 80)) on conflict do nothing;
  select count(*) into n from reports where gbairai_id = p_id;
  update gbairais set reports = n where id = p_id;
  return n;
end $$;

-- L'auteur supprime son gbairai avec le jeton gardé sur son téléphone
create or replace function public.delete_own_gbairai(p_id uuid, p_token text)
returns boolean language plpgsql security definer set search_path = public, extensions as $$
declare n int;
begin
  delete from gbairais where id = p_id and delete_hash = encode(extensions.digest(p_token, 'sha256'), 'hex');
  get diagnostics n = row_count;
  return n > 0;
end $$;

-- Quand un modérateur rétablit un gbairai (signalements remis à 0), on efface ses signalements
create or replace function public.reset_reports() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.reports = 0 and old.reports > 0 then delete from reports where gbairai_id = new.id; end if;
  return new;
end $$;
drop trigger if exists gbairais_reset_reports on public.gbairais;
create trigger gbairais_reset_reports after update of reports on public.gbairais
  for each row execute function public.reset_reports();

-- 4 bis. Pouvoirs de la modération -------------------------------------
-- Bloquer le téléphone qui a écrit ce gbairai, et effacer tous ses gbairais
create or replace function public.mod_ban_author(p_id uuid)
returns int language plpgsql security definer set search_path = public as $$
declare f text; n int;
begin
  if not is_moderator() then raise exception 'réservé à l’administrateur'; end if;
  select fp into f from gbairais where id = p_id;
  if f is null then return 0; end if;
  insert into bans (fp) values (f) on conflict do nothing;
  delete from gbairais where fp = f;
  get diagnostics n = row_count;
  return n;
end $$;

create or replace function public.mod_unban_all()
returns int language plpgsql security definer set search_path = public as $$
declare n int;
begin
  if not is_moderator() then raise exception 'réservé à l’administrateur'; end if;
  delete from bans; get diagnostics n = row_count; return n;
end $$;

create or replace function public.mod_ban_count()
returns int language sql stable security definer set search_path = public as $$
  select case when is_moderator() then (select count(*)::int from bans) else 0 end;
$$;

-- Bouton d'urgence : effacer tous les gbairais
create or replace function public.mod_purge_all()
returns int language plpgsql security definer set search_path = public as $$
declare n int;
begin
  if not is_moderator() then raise exception 'réservé à l’administrateur'; end if;
  delete from gbairais where true; get diagnostics n = row_count; return n;
end $$;

grant execute on function public.mod_ban_author, public.mod_unban_all, public.mod_ban_count,
  public.mod_purge_all to authenticated;

grant execute on function public.publish_gbairai, public.react_gbairai, public.report_gbairai,
  public.delete_own_gbairai, public.is_moderator to anon, authenticated;

-- 4. Temps réel (le fil se met à jour tout seul) ------------------------
do $$ begin
  alter publication supabase_realtime add table public.gbairais;
exception when others then null; end $$;
do $$ begin
  alter publication supabase_realtime add table public.settings;
exception when others then null; end $$;

-- 5. Ménage automatique toutes les heures (facultatif) ------------------
-- Activez d'abord l'extension pg_cron : Database → Extensions → pg_cron
-- puis exécutez :
-- select cron.schedule('purge-gbairais', '0 * * * *',
--   $$ delete from public.gbairais where created_at < now() - interval '24 hours' $$);

-- 6. Vous déclarer comme administrateur (une seule fois) -----------------
-- a) Authentication → Users → Add user : VOTRE e-mail + un mot de passe solide, cochez « Auto Confirm User »
-- b) puis exécutez, avec votre e-mail :
-- insert into public.moderators (user_id)
--   select id from auth.users where email = 'votre-email@exemple.com';
-- Un 2e administrateur est refusé par la base. Pour changer d'administrateur :
-- delete from public.moderators;  puis refaites l'étape b) avec le nouvel e-mail.
