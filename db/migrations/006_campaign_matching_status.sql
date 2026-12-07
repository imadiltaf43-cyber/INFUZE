-- 006: campaign status MATCHING (SRDS UC-07 step 4: "updates the campaign status to Matching").
-- Lifecycle: DRAFT → MATCHING (recommendations ready) → ACTIVE (agreement) → LIVE → COMPLETED.

alter table campaigns drop constraint if exists campaigns_status_check;
alter table campaigns add constraint campaigns_status_check
  check (status in ('DRAFT', 'MATCHING', 'ACTIVE', 'LIVE', 'COMPLETED'));

-- Campaigns that already have recommendations are in the Matching stage.
update campaigns c set status = 'MATCHING', updated_at = now()
 where c.status = 'DRAFT'
   and exists (select 1 from creator_matches m where m.campaign_id = c.id);
