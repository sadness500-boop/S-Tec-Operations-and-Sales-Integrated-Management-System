-- =====================================================================
-- v1.12.0  인원명부(사원명부) — 통합관리 콘솔에서 한 번 올리면 모든 프로그램이 같이 씁니다
--   · 콘솔 「👥 인원명부」에서 인사 시스템 「사원명부」 엑셀을 올리면
--     지사(조직)별로 통째로 바꿔 넣습니다(올린 지사의 예전 명부는 새 명부로 대체).
--   · 저장하는 칸: 사번 · 성명 · 소속(회사·지사·부서·부서코드·사업장) · 직위 · 직급 · 직책 · 직원구분 · 직군 · 직종 · 직무
--                 급여유형 · 입사일 · 그룹입사일 · 재직상태 · 수습 · 퇴사일 · 계약기간 · 성별 · 생년월일 · 근무유형
--   · 저장하지 않는 칸(엑셀에서 읽지도 않음): 주민번호 · 주소 · 휴대폰 · 이메일 · 신장 · 몸무게 · 학력 · 군복무 · 추천인 등
--   · 표는 직접 읽을 수 없고(RLS) 아래 함수로만 — 각 프로그램의 관리범위(조직별 수정/보기) 안의 사람만 돌려줍니다.
--   · 사업장별 인원(보안·미화·기타, 남·여)은 기준정보(master_get)의 rsites 로 모든 프로그램 사업장 목록에 반영됩니다.
--   Supabase › SQL Editor 에서 한 번 실행하세요.   Designed & Developed by Rat Rae Choi
-- =====================================================================

create table if not exists public.roster (
  id            bigserial primary key,
  ou_id         text not null,                 -- 지사(조직) 번호 — 예: O02 동부지사
  company       text not null default '',      -- 근무지(회사) 예: 에스텍베스트
  branch        text not null default '',      -- 상위부서 원문
  dept          text not null default '',      -- 소속부서 원문 (예: 한국제지 온산(미화))
  dept_code     text not null default '',
  site          text not null default '',      -- 맞춘 사업장 이름 (지사 사무 인원은 '')
  emp_no        text not null default '',
  name          text not null default '',
  pos           text not null default '',      -- 직위
  grade         text not null default '',      -- 직급
  duty          text not null default '',      -- 직책 (보안요원 · 여미화원 …)
  emp_kind      text not null default '',      -- 직원구분 (정규직 …)
  job_group     text not null default '',      -- 직군
  job_kind      text not null default '',      -- 직종 (경비원(감단직) · 일반직 …)
  job           text not null default '',      -- 직무 (SE요원 · (일반)청소 …)
  pay_type      text not null default '',      -- 급여유형
  hire          date,
  group_hire    date,
  status        text not null default '',      -- 재직상태
  probation     text not null default '',
  probation_end date,
  leave         date,
  contract_from date,
  contract_to   date,
  gender        text not null default '',
  birth         date,
  work_type     text not null default '',      -- 근무유형 (주간(1111133)A …)
  updated_at    timestamptz not null default now(),
  updated_by    uuid
);
create index if not exists roster_ou_idx on public.roster(ou_id);
create index if not exists roster_site_idx on public.roster(site);
alter table public.roster enable row level security;   -- 정책 없음 = 표 직접 접근 불가, 아래 함수로만
revoke all on public.roster from anon, authenticated;

create table if not exists public.roster_meta (
  ou_id       text primary key,
  rows        int not null default 0,
  file        text not null default '',
  note        text not null default '',
  updated_at  timestamptz not null default now(),
  updated_by  uuid,
  by_name     text not null default ''
);
alter table public.roster_meta enable row level security;
revoke all on public.roster_meta from anon, authenticated;

create or replace function public._rnorm(p text) returns text
language sql immutable as $$
  select regexp_replace(regexp_replace(lower(coalesce(p, '')), '주식회사|\(주\)|㈜', '', 'g'), '[\s()（）·.\-]', '', 'g')
$$;

create or replace function public._rdate(p text) returns date
language plpgsql immutable as $$
begin
  if coalesce(p, '') = '' then return null; end if;
  return to_date(substr(regexp_replace(p, '[./]', '-', 'g'), 1, 10), 'YYYY-MM-DD');
exception when others then return null;
end $$;

-- 명부를 올릴 수 있는지 — 제작자·관리자는 모두, 조직 관리자는 맡은 조직(과 그 아래)만
create or replace function public._roster_can_put(p_ou text) returns boolean
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles; m public.org_managers;
begin
  select * into me from public.profiles where id = auth.uid();
  if not found or me.status <> 'active' then return false; end if;
  if me.role in ('owner','admin') then return true; end if;
  m := public._mgr();
  return m.user_id is not null and public._ou_under(p_ou, m.orgs);
end $$;

-- 올리기: p_ous = 바꿔 넣을 지사 번호들, p_rows = 사람 목록(각 줄 ou_id 는 p_ous 안이어야 함)
create or replace function public.roster_put(p_ous text[], p_rows jsonb, p_file text default '', p_note text default '') returns json
language plpgsql security definer set search_path = public as $$
declare o text; r jsonb; n int := 0; nm text;
begin
  if auth.uid() is null then raise exception '로그인이 필요합니다'; end if;
  if coalesce(array_length(p_ous, 1), 0) = 0 then raise exception '바꿀 조직이 없습니다'; end if;
  if jsonb_typeof(p_rows) <> 'array' then raise exception '목록 형식이 아닙니다'; end if;
  if jsonb_array_length(p_rows) > 20000 then raise exception '한 번에 2만 명까지 올릴 수 있습니다'; end if;
  if octet_length(p_rows::text) > 8000000 then raise exception '자료가 너무 큽니다(8MB 초과)'; end if;
  foreach o in array p_ous loop
    if not exists (select 1 from public.org_units where id = o) then raise exception '없는 조직 번호: %', o; end if;
    if not public._roster_can_put(o) then raise exception '「%」 명부를 올릴 권한이 없습니다', (select name from public.org_units where id = o); end if;
  end loop;
  for r in select * from jsonb_array_elements(p_rows) loop
    if not (r->>'ou_id' = any(p_ous)) then raise exception '조직 번호가 맞지 않는 줄이 있습니다: %', r->>'name'; end if;
  end loop;
  select coalesce(name, email, '') into nm from public.profiles where id = auth.uid();
  delete from public.roster where ou_id = any(p_ous);
  insert into public.roster(ou_id, company, branch, dept, dept_code, site, emp_no, name, pos, grade, duty, emp_kind, job_group, job_kind, job,
                            pay_type, hire, group_hire, status, probation, probation_end, leave, contract_from, contract_to, gender, birth, work_type, updated_by)
  select x->>'ou_id', left(coalesce(x->>'company',''),60), left(coalesce(x->>'branch',''),60), left(coalesce(x->>'dept',''),120), left(coalesce(x->>'dept_code',''),30),
         left(coalesce(x->>'site',''),120), left(coalesce(x->>'emp_no',''),30), left(coalesce(x->>'name',''),40), left(coalesce(x->>'pos',''),30), left(coalesce(x->>'grade',''),30),
         left(coalesce(x->>'duty',''),40), left(coalesce(x->>'emp_kind',''),30), left(coalesce(x->>'job_group',''),30), left(coalesce(x->>'job_kind',''),40), left(coalesce(x->>'job',''),40),
         left(coalesce(x->>'pay_type',''),20), public._rdate(x->>'hire'), public._rdate(x->>'group_hire'), left(coalesce(x->>'status',''),20), left(coalesce(x->>'probation',''),10),
         public._rdate(x->>'probation_end'), public._rdate(x->>'leave'), public._rdate(x->>'contract_from'), public._rdate(x->>'contract_to'),
         left(coalesce(x->>'gender',''),4), public._rdate(x->>'birth'), left(coalesce(x->>'work_type',''),40), auth.uid()
    from jsonb_array_elements(p_rows) x;   -- v1.13.1 별칭 x (변수 r 과 이름이 겹쳐 "column reference r is ambiguous" 오류 났음)
  get diagnostics n = row_count;
  foreach o in array p_ous loop
    insert into public.roster_meta(ou_id, rows, file, note, updated_at, updated_by, by_name)
    values (o, (select count(*) from public.roster where ou_id = o), left(coalesce(p_file,''),120), left(coalesce(p_note,''),200), now(), auth.uid(), coalesce(nm,''))
    on conflict (ou_id) do update set rows = excluded.rows, file = excluded.file, note = excluded.note, updated_at = now(), updated_by = auth.uid(), by_name = excluded.by_name;
  end loop;
  perform public._admin_log(null, 'roster_put', '인원명부 ' || n || '명 · ' ||
    (select string_agg(name, ', ') from public.org_units where id = any(p_ous)) ||
    case when coalesce(p_file,'') <> '' then ' · ' || left(p_file, 80) else '' end);
  return json_build_object('ok', true, 'count', n, 'updated_at', now());
end $$;

-- 지사 명부 지우기
create or replace function public.roster_clear(p_ou text) returns json
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  if not public._roster_can_put(p_ou) then raise exception '권한이 없습니다'; end if;
  delete from public.roster where ou_id = p_ou; get diagnostics n = row_count;
  delete from public.roster_meta where ou_id = p_ou;
  perform public._admin_log(null, 'roster_clear', '인원명부 지움 · ' || coalesce((select name from public.org_units where id = p_ou), p_ou) || ' · ' || n || '명');
  return json_build_object('ok', true, 'count', n);
end $$;

-- 이 사람이 이 프로그램에서 이 조직 명부를 볼 수 있는지: 'edit' | 'view' | null
create or replace function public._roster_perm(p_app text, p_ou text) returns text
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles; m public.org_managers; e jsonb;
begin
  select * into me from public.profiles where id = auth.uid();
  if not found or me.status <> 'active' then return null; end if;
  if me.role in ('owner','admin') then return 'edit'; end if;
  m := public._mgr();
  if m.user_id is not null and public._ou_under(p_ou, m.orgs) then return 'edit'; end if;
  if coalesce(p_app, '') in ('', 'stim') then return null; end if;
  e := public._eff_app_rules(me.id, p_app);
  if e->>'src' = 'none' then return null; end if;    -- 범위가 하나도 없으면 명부는 보이지 않음
  return public._eff_perm(e, p_ou);
end $$;

-- 명부 읽기 (프로그램 코드별 관리범위 안만)
create or replace function public.roster_get(p_app text default 'stim') returns json
language plpgsql stable security definer set search_path = public as $$
begin
  if auth.uid() is null then return json_build_object('ok', false, 'reason', 'no_session'); end if;
  return json_build_object('ok', true,
    'rows', coalesce((select json_agg(json_build_object(
        'ou_id', r.ou_id, 'org', o.name, 'company', r.company, 'branch', r.branch, 'dept', r.dept, 'dept_code', r.dept_code, 'site', r.site,
        'emp_no', r.emp_no, 'name', r.name, 'pos', r.pos, 'grade', r.grade, 'duty', r.duty, 'emp_kind', r.emp_kind, 'job_group', r.job_group,
        'job_kind', r.job_kind, 'job', r.job, 'pay_type', r.pay_type, 'hire', r.hire, 'group_hire', r.group_hire, 'status', r.status,
        'probation', r.probation, 'probation_end', r.probation_end, 'leave', r.leave, 'contract_from', r.contract_from, 'contract_to', r.contract_to,
        'gender', r.gender, 'birth', r.birth, 'work_type', r.work_type, 'perm', p.perm) order by o.sort, r.site, r.dept, r.name)
      from public.roster r join public.org_units o on o.id = r.ou_id
      cross join lateral (select public._roster_perm(p_app, r.ou_id) perm) p
      where p.perm is not null), '[]'::json),
    'meta', coalesce((select json_agg(json_build_object('ou_id', m.ou_id, 'org', o.name, 'rows', m.rows, 'file', m.file, 'note', m.note,
        'updated_at', m.updated_at, 'by', m.by_name) order by o.sort)
      from public.roster_meta m join public.org_units o on o.id = m.ou_id where public._roster_perm(p_app, m.ou_id) is not null), '[]'::json));
end $$;

-- 사업장별 인원 (이름 없이 숫자만) — 모든 프로그램의 사업장 목록 · 조직현황에 씀
create or replace function public._roster_sites() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('name', s.site, 'org', o.name, 'ou', s.ou_id, 'company', s.company,
      'total', s.total, 'm', s.m, 'f', s.f, 'sec', s.sec, 'cln', s.cln, 'etc', s.total - s.sec - s.cln,
      'work', concat_ws('/', case when s.sec > 0 then '보안' end, case when s.cln > 0 then '미화' end, case when s.total - s.sec - s.cln > 0 then '기타' end),
      'alias', s.alias, 'codes', s.codes, 'roster', true) order by o.sort, s.site), '[]'::jsonb)
  from (select ou_id, site, max(company) company, count(*)::int total,
               count(*) filter (where gender = '남')::int m, count(*) filter (where gender = '여')::int f,
               count(*) filter (where duty ~ '보안|경비|경호|SE' or job_kind ~ '경비' or job ~ 'SE요원')::int sec,
               count(*) filter (where not (duty ~ '보안|경비|경호|SE' or job_kind ~ '경비' or job ~ 'SE요원') and (duty ~ '미화|청소' or job ~ '청소|미화'))::int cln,
               to_jsonb(array_agg(distinct dept)) alias, to_jsonb(array_agg(distinct dept_code)) codes
          from public.roster where site <> '' and coalesce(status, '') !~ '퇴사' group by ou_id, site) s
  join public.org_units o on o.id = s.ou_id
$$;

create or replace function public.roster_sites() returns json
language plpgsql stable security definer set search_path = public as $$
declare pr public.profiles;
begin
  select * into pr from public.profiles where id = auth.uid();
  if not found or pr.status <> 'active' then return json_build_object('ok', false); end if;
  return json_build_object('ok', true, 'sites', public._roster_sites(),
    'orgs', coalesce((select json_object_agg(ou_id, n) from (select ou_id, count(*) n from public.roster where coalesce(status,'') !~ '퇴사' group by ou_id) x), '{}'::json));
end $$;

-- 기준정보에 명부 사업장(rsites)을 함께 내려보냄 — StecMaster.mergeSites 가 모든 프로그램 사업장 목록에 반영
create or replace function public.master_get() returns json
language plpgsql stable security definer set search_path = public as $$
declare pr public.profiles;
begin
  select * into pr from public.profiles where id = auth.uid();
  if not found or pr.status <> 'active' then return json_build_object('ok', false); end if;
  return json_build_object('ok', true,
    'companies', coalesce((select v from public.master_data where k = 'companies'), '[]'::jsonb),
    'orgs',      coalesce((select v from public.master_data where k = 'orgs'), '[]'::jsonb),
    'sites',     coalesce((select v from public.master_data where k = 'sites'), '[]'::jsonb),
    'rsites',    public._roster_sites(),
    'updated_at', greatest((select max(updated_at) from public.master_data), (select max(updated_at) from public.roster_meta)));
end $$;

-- 관리범위 창 · 조직현황: 근태관리 사업장 + 명부에만 있는 사업장(id 'r:이름')
create or replace function public.scope_site_list() returns json
language plpgsql stable security definer set search_path = public as $$
declare me public.profiles; m public.org_managers;
begin
  select * into me from public.profiles where id = auth.uid();
  if me.id is null then raise exception '로그인이 필요합니다'; end if;
  m := public._mgr();
  if not (me.role in ('owner','admin') or m.user_id is not null) then raise exception '권한이 없습니다'; end if;
  return coalesce((select json_agg(x order by x->>'name') from (
    select json_build_object('id', substr(d.k, 6), 'name', coalesce(d.v->'site'->>'name', substr(d.k, 6)), 'org', coalesce(d.v->'site'->>'org', ''),
             'n', (select count(*) from public.roster r where r.site = coalesce(d.v->'site'->>'name', '') and coalesce(r.status,'') !~ '퇴사')) x
      from public.shared_data d
     where d.k like 'site:%'
       and (me.role in ('owner','admin') or public._ou_under(coalesce(d.v->'site'->>'org', ''), m.orgs))
    union all
    select json_build_object('id', 'r:' || (s->>'name'), 'name', s->>'name', 'org', s->>'ou', 'n', (s->>'total')::int, 'roster', true)
      from jsonb_array_elements(public._roster_sites()) s
     where not exists (select 1 from public.shared_data d where d.k like 'site:%' and public._rnorm(d.v->'site'->>'name') = public._rnorm(s->>'name'))
       and (me.role in ('owner','admin') or public._ou_under(s->>'ou', m.orgs))) q), '[]'::json);
end $$;

revoke all on function public.roster_put(text[], jsonb, text, text) from public, anon;
revoke all on function public.roster_clear(text) from public, anon;
revoke all on function public.roster_get(text) from public, anon;
revoke all on function public.roster_sites() from public, anon;
revoke all on function public._roster_sites() from public, anon, authenticated;
revoke all on function public._roster_perm(text, text) from public, anon, authenticated;
revoke all on function public._roster_can_put(text) from public, anon, authenticated;
grant execute on function public.roster_put(text[], jsonb, text, text) to authenticated;
grant execute on function public.roster_clear(text) to authenticated;
grant execute on function public.roster_get(text) to authenticated;
grant execute on function public.roster_sites() to authenticated;
grant execute on function public.master_get() to authenticated;
grant execute on function public.scope_site_list() to authenticated;
