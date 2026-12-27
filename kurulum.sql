-- Supabase > SQL Editor'e yapıştır ve BİR KEZ çalıştır
create table kl_cards(id bigint generated always as identity primary key, name text not null, img text not null, elo int not null default 1200, wins int not null default 0, losses int not null default 0);
create table kl_settings(id int primary key check(id=1), daily_limit int not null default 10, open boolean not null default true);
create table kl_votes(id bigint generated always as identity primary key, user_id uuid not null, winner bigint not null references kl_cards on delete cascade, loser bigint not null references kl_cards on delete cascade, created_at timestamptz not null default now());
create unique index kl_once on kl_votes(user_id, least(winner,loser), greatest(winner,loser));
insert into kl_settings(id) values(1);
insert into kl_cards(name,img) values ('KING AMED','king-amed.jpg'),('MUHAMMED (Amed)','muhammed-amed.jpg'),('MUHAMMED (GS)','muhammed-gs.jpg'),('ŞİYAR','siyar.jpg'),('AKIN','akin.jpg'),('ÂŞTİ','asti.jpg'),('XAL HABİP','xal-habip.jpg'),('CABO','cabo.jpg'),('YUSUF','yusuf.jpg'),('HARUN','harun.jpg');

create function kl_admin() returns boolean language sql stable as
$$ select coalesce(auth.jwt()->>'email','') = 'bahtiyrar12@gmail.com' $$;

alter table kl_cards enable row level security;
alter table kl_settings enable row level security;
alter table kl_votes enable row level security;
create policy c_read on kl_cards for select using (true);
create policy c_admin on kl_cards for all using (kl_admin()) with check (kl_admin());
create policy s_read on kl_settings for select using (true);
create policy s_admin on kl_settings for update using (kl_admin()) with check (kl_admin());
create policy v_own on kl_votes for select using (user_id = auth.uid());
grant select on kl_cards, kl_settings to anon, authenticated;
grant insert, update, delete on kl_cards to authenticated;
grant update on kl_settings to authenticated;
grant select on kl_votes to authenticated;

create function kl_vote(w bigint, l bigint) returns void language plpgsql security definer set search_path=public as $$
declare u uuid := auth.uid(); s kl_settings; a int; b int; d int;
begin
  if u is null then raise exception 'Oy için giriş yap'; end if;
  perform pg_advisory_xact_lock(hashtext(u::text));
  select * into s from kl_settings where id=1;
  if not s.open then raise exception 'Oylama kapalı'; end if;
  if (select count(*) from kl_votes where user_id=u and (created_at at time zone 'Europe/Istanbul')::date = (now() at time zone 'Europe/Istanbul')::date) >= s.daily_limit
    then raise exception 'Bugünkü oy hakkın bitti'; end if;
  perform 1 from kl_cards where id in (w,l) order by id for update;
  select elo into a from kl_cards where id=w;
  select elo into b from kl_cards where id=l;
  if w=l or a is null or b is null then raise exception 'Geçersiz eşleşme'; end if;
  insert into kl_votes(user_id,winner,loser) values(u,w,l);
  d := greatest(1, round(24*(1-1/(1+power(10,(b-a)/400.0)))));
  update kl_cards set elo=elo+d, wins=wins+1 where id=w;
  update kl_cards set elo=greatest(100,elo-d), losses=losses+1 where id=l;
exception when unique_violation then raise exception 'Bu eşleşmeye zaten oy verdin';
end $$;

create function kl_reset() returns void language plpgsql security definer set search_path=public as $$
begin
  if not kl_admin() then raise exception 'Yetkin yok'; end if;
  delete from kl_votes where true;
  update kl_cards set elo=1200, wins=0, losses=0 where true;
end $$;
revoke execute on function kl_vote(bigint,bigint), kl_reset() from public, anon;
grant execute on function kl_vote(bigint,bigint), kl_reset() to authenticated;

insert into storage.buckets(id,name,public) values('kartlar','kartlar',true) on conflict do nothing;
create policy kl_files on storage.objects for all to authenticated
  using (bucket_id='kartlar' and public.kl_admin()) with check (bucket_id='kartlar' and public.kl_admin());
