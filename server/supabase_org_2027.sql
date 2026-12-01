-- =====================================================================
-- 2026.12.01 조직개편 — 「[별첨] 2027년 전사 조직도(변경 후)」 반영 (조직 이름·위치만, 개인 이름 없음)
--   · 있던 조직은 번호(id)를 그대로 두고 이름·위치만 바꿉니다(관리범위·사업장 연결 유지)
--   · 새 조직은 G156~ 번호로 추가, 없어진 조직은 지웁니다(연결된 사람·사업장·관리범위 없음 확인)
--   Designed & Developed by Rat Rae Choi
-- =====================================================================
begin;

-- 1) 시큐리티사업부문
update public.org_units set name = '송파지사'     where id = 'G007';   -- 서울본부 (구 롯데지사)
update public.org_units set name = '경기의료지사' where id = 'G018';   -- 메디칼본부 (구 성빈센트지사)
update public.org_units set name = 'PS본부'       where id = 'G039';   -- 구 HS본부

-- 2) 인프라사업부문 — 자산관리 1·2·3본부, 방제사업본부, PM사업본부
insert into public.org_units (id, name, kind, parent, sort, join_open) values
  ('G162', '자산관리3본부', '본부', 'G045', 35, true),
  ('G163', '쿠팡지사',      '지사', 'G162', 10, true)
on conflict (id) do nothing;
update public.org_units set name = '경기센터' where id = 'G054';       -- 구 경기남부센터
update public.org_units set parent = 'G052', sort = 60 where id = 'G103';   -- 방제연구소 → 방제사업본부
update public.org_units set name = 'PM사업본부', parent = 'G045', sort = 50 where id = 'G060';
update public.org_units set parent = 'G060', sort = 20 where id = 'G064';   -- LM팀
update public.org_units set parent = 'G060', sort = 30 where id = 'G065';   -- 투자자문팀
update public.org_units set sort = 10 where id = 'G061';                    -- 자산운영팀

-- 3) 환경사업부문 — RS사업부 › RS사업팀 › 지원파트 · 영업파트 · 중앙센터 · 영남센터
insert into public.org_units (id, name, kind, parent, sort, join_open) values
  ('G164', '지원파트', '파트', 'G067', 5, true),
  ('G165', '영업파트', '파트', 'G067', 6, true)
on conflict (id) do nothing;

-- 4) 소방사업부문 — 소방사업본부 › 마케팅팀 · SCM센터 · 소방연구센터
update public.org_units set name = '소방연구센터', kind = '센터', parent = 'G071', sort = 40 where id = 'G104';

-- 5) 마케팅부문 — 마케팅 1·2·3본부, 전략영업본부, AI융합 1·2본부(› AI시스템연구센터)
update public.org_units set name = '전략영업본부', parent = 'G074', sort = 60 where id = 'G082';
update public.org_units set name = 'AI융합1본부',  parent = 'G074', sort = 70 where id = 'G080';
update public.org_units set name = 'AI융합2본부',  parent = 'G074', sort = 80 where id = 'G081';
update public.org_units set name = 'AI시스템연구센터', kind = '센터', parent = 'G081', sort = 10 where id = 'G105';

-- 6) 본사 지원 조직 — 인사법무지원그룹 · 경영지원그룹 · 안전환경그룹 · 전략기획팀 · 해외사업부
insert into public.org_units (id, name, kind, parent, sort, join_open) values
  ('G156', '인사법무지원그룹', '실', 'G001', 60, true),
  ('G157', '경영지원그룹',     '실', 'G001', 70, true),
  ('G158', '준법경영팀',       '팀', 'G156', 50, true),
  ('G159', '구매·총무파트',    '파트', 'G087', 20, true),
  ('G160', '정보보호파트',     '파트', 'G158', 10, true),
  ('G161', '진단파트',         '파트', 'G158', 20, true)
on conflict (id) do nothing;
update public.org_units set parent = 'G156', sort = 10 where id = 'G086';                       -- 인사지원팀
update public.org_units set parent = 'G156', sort = 20 where id = 'G084';                       -- 인사팀
update public.org_units set name = '인재개발팀', parent = 'G156', sort = 30 where id = 'G090';  -- 구 인재채용팀
update public.org_units set parent = 'G156', sort = 40 where id = 'G087';                       -- 법무팀
update public.org_units set name = '법무파트', sort = 10 where id = 'G089';                     -- 구 법무·총무파트
update public.org_units set parent = 'G157', sort = 10 where id = 'G100';                       -- 경영관리팀
update public.org_units set parent = 'G157', sort = 20 where id = 'G091';                       -- 재무팀(회계파트 · 자금파트)
update public.org_units set parent = 'G157', sort = 30 where id = 'G099';                       -- 경영정보팀
update public.org_units set name = '공시·IR팀', kind = '팀', parent = 'G157', sort = 40 where id = 'G088';
update public.org_units set name = '안전환경그룹', kind = '실', parent = 'G001', sort = 80 where id = 'G095';
update public.org_units set parent = 'G001', sort = 90  where id = 'G101';                      -- 전략기획팀
update public.org_units set parent = 'G001', sort = 100 where id = 'G106';                      -- 해외사업부

-- 7) 계열사
update public.org_units set name = '자산관리사업본부' where id = 'G110';                         -- 에스텍에이스
update public.org_units set parent = 'G110', sort = 30 where id = 'G115';                       -- 서울지사
update public.org_units set parent = 'G110', sort = 40 where id = 'G116';                       -- 중부지사
update public.org_units set name = '경기의료지사', sort = 50 where id = 'G113';                 -- 구 성빈센트지사
update public.org_units set parent = 'G110', sort = 60 where id = 'G117';                       -- 대구지사
insert into public.org_units (id, name, kind, parent, sort, join_open) values
  ('G166', 'C&C지사', '지사', 'G135', 50, true),                                                -- 에스텍플러스 TS사업본부
  ('G167', '특경본부', '본부', 'G141', 20, true),                                                -- 에스텍프라임
  ('G168', '창원지사', '지사', 'G167', 20, true)
on conflict (id) do nothing;
update public.org_units set parent = 'G167', sort = 10 where id = 'G143';                       -- 프라임 중앙지사 → 특경본부

-- 8) 없어진 조직 (사람·사업장·관리범위 연결 없음)
delete from public.org_units where id in ('G085','G094','G102','G079','G062','G063','G059','G049','G111','G114','G130','G083')
  and not exists (select 1 from public.org_units c where c.parent = org_units.id and c.id not in ('G085','G094','G102','G079','G062','G063','G059','G049','G111','G114','G130','G083'));

commit;

select count(*) as org_units, count(*) filter (where parent is not null and parent not in (select id from public.org_units)) as orphans from public.org_units;
