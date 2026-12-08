-- v1.11.7 「Daily Inspection Route(일일 점검 경로)」 메인화면 등록 — 「오늘의 뽑기판」(sort 120) 바로 앞(sort 115)
-- Supabase → SQL Editor에서 한 번 실행 (여러 번 실행해도 같은 결과)   Designed & Developed by Rat Rae Choi
-- 기록 표·공개 설정 등 프로그램 서버 SQL은 Daily-Inspection-Route 저장소의 server/supabase_stdr.sql 을 실행하세요(이 등록도 포함).
insert into public.program_registry (code, name, full_name, url, icon, color, sort, visible, beta, uses_access, note)
values ('stdr', '일일 점검 경로', 'Daily Inspection Route', 'https://sadness500-boop.github.io/Daily-Inspection-Route/', 'assets/apps/stdr.png', '#0C2350', 115, true, false, true,
        '카카오맵 점검 경로 · 구간별 실제 출발·도착 · km · 통행료 · 차량일지 엑셀')
on conflict (code) do update set name = excluded.name, full_name = excluded.full_name, url = excluded.url, icon = excluded.icon,
  color = excluded.color, sort = excluded.sort, note = excluded.note;
select code, name, sort from public.program_registry where sort between 100 and 130 order by sort;
