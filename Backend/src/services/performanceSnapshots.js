// PerformanceSnapshot (SRDS class diagram): campaign metrics per creator over time.
// saveSnapshot() stores them; getLatest() returns each creator's most recent snapshot for a
// campaign. Today the business records one 'final' snapshot per creator (UC-14); live
// monitoring will add 'periodic' snapshots later.
const pool = require('../db');

const toSnapshot = (r) => ({
  creatorId: r.creator_id,
  capturedAt: r.captured_at,
  kind: r.kind,
  reach: r.reach,
  impressions: r.impressions,
  likes: r.likes,
  comments: r.comments,
  shares: r.shares,
  // Total engagement: the recorded total, or likes + comments + shares when only the split is known.
  engagement: r.engagement ?? (r.likes != null || r.comments != null || r.shares != null
    ? (r.likes ?? 0) + (r.comments ?? 0) + (r.shares ?? 0) : null),
  clicks: r.clicks,
  conversions: r.conversions,
  deliverablesDelivered: r.deliverables_delivered,
  daysLate: r.days_late,
  payout: r.payout === null ? null : Number(r.payout),
  dataSource: r.data_source,
});

/**
 * saveSnapshot(): one row per creator. `metrics[i]`: { creatorId, reach?, impressions?, likes?,
 * comments?, shares?, engagement?, clicks?, conversions?, deliverablesDelivered?, daysLate?,
 * payout? }. `db` may be a transaction client.
 */
async function saveSnapshot(db, campaignId, metrics, { kind = 'periodic', dataSource = 'manual' } = {}) {
  const rows = metrics.map((m) => ({
    creator_id: m.creatorId,
    reach: m.reach ?? null,
    impressions: m.impressions ?? null,
    likes: m.likes ?? null,
    comments: m.comments ?? null,
    shares: m.shares ?? null,
    engagement: m.engagement ?? null,
    clicks: m.clicks ?? null,
    conversions: m.conversions ?? null,
    deliverables_delivered: m.deliverablesDelivered ?? null,
    days_late: m.daysLate ?? null,
    payout: m.payout ?? null,
  }));
  await db.query(
    `insert into performance_snapshots (campaign_id, creator_id, kind, data_source, reach,
        impressions, likes, comments, shares, engagement, clicks, conversions,
        deliverables_delivered, days_late, payout)
     select $1, x.creator_id, $2, $3, x.reach, x.impressions, x.likes, x.comments, x.shares,
            x.engagement, x.clicks, x.conversions, x.deliverables_delivered, x.days_late, x.payout
       from jsonb_to_recordset($4::jsonb) as x(creator_id uuid, reach int, impressions int,
            likes int, comments int, shares int, engagement int, clicks int, conversions int,
            deliverables_delivered int, days_late int, payout numeric)`,
    [campaignId, kind, dataSource, JSON.stringify(rows)]
  );
  return true;
}

/** getLatest(): each creator's most recent snapshot for the campaign (final ones first). */
async function getLatest(db, campaignId) {
  const { rows } = await db.query(
    `select distinct on (creator_id) *
       from performance_snapshots
      where campaign_id = $1
      order by creator_id, (kind = 'final') desc, captured_at desc`,
    [campaignId]
  );
  return rows.map(toSnapshot);
}

module.exports = { saveSnapshot, getLatest };
