-- =====================================================================
-- v1.12.0  내 정보 (사진 · 소속 · 직책 · 전화 · 이메일 …) — 한 번 등록하면 14개 프로그램이 같이 씀
--   profiles.me jsonb : { photo, title, org, tel, fax, email, mobile, note }
--   my_info()            : 내 정보 읽기 (이름 · 아이디 · 휴대폰 · 소속 조직 경로 + me)
--   my_info_save(...)    : 내 정보 저장 (사진은 작은 JPEG data URL, 400KB 이하)
--   Supabase › SQL Editor 에서 한 번 실행하세요.   Designed & Developed by Rat Rae Choi
-- =====================================================================
alter table public.profiles add column if not exists me jsonb not null default '{}'::jsonb;

create or replace function public.my_info() returns json
language plpgsql stable security definer set search_path = public as $$
declare pr public.profiles; path text;
begin
  select * into pr from public.profiles where id = auth.uid();
  if not found then return json_build_object('ok', false); end if;
  if pr.org_id is not null then
    with recursive c(id, name, parent, n) as (
      select id, name, parent, 0 from public.org_units where id = pr.org_id
      union all select o.id, o.name, o.parent, c.n + 1 from public.org_units o join c on o.id = c.parent where c.n < 20)
    select string_agg(name, ' › ' order by n desc) into path from c where parent is not null or n = 0;
  end if;
  return json_build_object('ok', true, 'name', pr.name, 'email', pr.email, 'phone', pr.phone, 'dept', pr.dept,
    'org_id', pr.org_id, 'org_path', coalesce(path, ''), 'me', coalesce(pr.me, '{}'::jsonb));
end $$;

create or replace function public.my_info_save(p_name text, p_phone text, p_me jsonb) returns json
language plpgsql security definer set search_path = public as $$
declare m jsonb := '{}'; k text; v text;
begin
  if auth.uid() is null then raise exception '로그인이 필요합니다'; end if;
  if p_me is not null and jsonb_typeof(p_me) <> 'object' then raise exception '형식이 올바르지 않습니다'; end if;
  foreach k in array array['title','org','tel','fax','email','mobile','note','photo'] loop
    v := coalesce(p_me->>k, '');
    if k = 'photo' then
      if v <> '' and (v !~ '^data:image/(jpeg|png|webp);base64,' or length(v) > 400000) then raise exception '사진은 400KB 이하 그림만 넣을 수 있습니다'; end if;
    else v := left(trim(v), case when k = 'note' then 300 else 120 end); end if;
    if v <> '' then m := m || jsonb_build_object(k, v); end if;
  end loop;
  update public.profiles set
    name  = case when coalesce(trim(p_name), '') <> '' then left(trim(p_name), 40) else name end,
    phone = case when p_phone is not null then left(trim(p_phone), 40) else phone end,
    me = m
  where id = auth.uid();
  return public.my_info();
end $$;

revoke all on function public.my_info() from public, anon;
revoke all on function public.my_info_save(text, text, jsonb) from public, anon;
grant execute on function public.my_info() to authenticated;
grant execute on function public.my_info_save(text, text, jsonb) to authenticated;
