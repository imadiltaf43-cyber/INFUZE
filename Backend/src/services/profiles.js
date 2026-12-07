// Business and Creator profiles (SRDS UC-01 step 5 and UC-03 Manage Profile).
const pool = require('../db');

const toBusiness = (r) => ({
  id: r.id,
  userId: r.user_id,
  email: r.email,
  businessName: r.business_name,
  industry: r.industry,
  location: r.location,
  website: r.website,
  memberSince: r.created_at,
  profileComplete: Boolean(r.business_name && r.industry && r.location),
});

const toCreator = (r) => ({
  id: r.id,
  userId: r.user_id,
  email: r.email,
  displayName: r.display_name,
  niche: r.niche,
  nicheSource: r.niche_source, // 'manual' (picked by the creator) or 'detected' from content
  location: r.location,
  bio: r.bio,
  pricePerPost: r.price_per_post === null ? null : Number(r.price_per_post),
  memberSince: r.created_at,
  // The niche is detected from the linked social profiles, so it is not required here.
  profileComplete: Boolean(r.display_name && r.location),
});

/**
 * Creates the matching profile row for a new account. Call inside the
 * registration transaction with that transaction's client.
 */
/** createBusinessProfile(): the empty business profile created at registration. */
async function createBusinessProfile(db, user) {
  await db.query(
    `insert into business_profiles (user_id, business_name) values ($1, $2)
     on conflict (user_id) do nothing`,
    [user.id, user.full_name || user.email.split('@')[0]]
  );
}

/** createCreatorProfile(): the empty creator profile created at registration. */
async function createCreatorProfile(db, user) {
  await db.query(
    `insert into creator_profiles (user_id, display_name) values ($1, $2)
     on conflict (user_id) do nothing`,
    [user.id, user.full_name || null]
  );
}

/** The matching profile for the user's role (Register Account: "Select Role"). */
async function createProfileFor(db, user) {
  return user.role === 'business' ? createBusinessProfile(db, user) : createCreatorProfile(db, user);
}

/** viewProfile() for a business. Creates the row if an older account lacks one. */
async function getBusinessProfile(userId) {
  const sql = `select b.*, u.email from business_profiles b join users u on u.id = b.user_id
               where b.user_id = $1`;
  let r = await pool.query(sql, [userId]);
  if (!r.rows[0]) {
    const u = (await pool.query('select * from users where id = $1', [userId])).rows[0];
    if (!u) return null;
    await createProfileFor(pool, u);
    r = await pool.query(sql, [userId]);
  }
  return toBusiness(r.rows[0]);
}

/** viewProfile() for a creator. Creates the row if an older account lacks one. */
async function getCreatorProfile(userId) {
  const sql = `select c.*, u.email from creator_profiles c join users u on u.id = c.user_id
               where c.user_id = $1`;
  let r = await pool.query(sql, [userId]);
  if (!r.rows[0]) {
    const u = (await pool.query('select * from users where id = $1', [userId])).rows[0];
    if (!u) return null;
    await createProfileFor(pool, u);
    r = await pool.query(sql, [userId]);
  }
  return toCreator(r.rows[0]);
}

/** updateProfile() for a business; also keeps users.full_name in sync. */
async function updateBusinessProfile(userId, d) {
  await getBusinessProfile(userId); // make sure the row exists
  const client = await pool.connect();
  try {
    await client.query('begin');
    await client.query(
      `update business_profiles
          set business_name = $2, industry = $3, location = $4, website = $5, updated_at = now()
        where user_id = $1`,
      [userId, d.businessName, d.industry ?? null, d.location ?? null, d.website ?? null]
    );
    await client.query('update users set full_name = $2 where id = $1', [userId, d.businessName]);
    await client.query('commit');
  } catch (e) {
    await client.query('rollback');
    throw e;
  } finally {
    client.release();
  }
  return getBusinessProfile(userId);
}

/**
 * updateProfile() for a creator; also keeps users.full_name in sync.
 * A niche the creator picks is kept as 'manual' (refreshes will not overwrite it);
 * leaving it empty keeps the current (detected) niche.
 */
async function updateCreatorProfile(userId, d) {
  const current = await getCreatorProfile(userId);
  const nicheChanged = d.niche && d.niche !== current.niche;
  const client = await pool.connect();
  try {
    await client.query('begin');
    await client.query(
      `update creator_profiles
          set display_name = $2, niche = coalesce($3, niche), location = $4, bio = $5,
              price_per_post = $6,
              niche_source = case when $7 then 'manual' else niche_source end,
              updated_at = now()
        where user_id = $1`,
      [userId, d.displayName, d.niche ?? null, d.location, d.bio ?? null, d.pricePerPost ?? null,
        Boolean(nicheChanged)]
    );
    await client.query('update users set full_name = $2 where id = $1', [userId, d.displayName]);
    await client.query('commit');
  } catch (e) {
    await client.query('rollback');
    throw e;
  } finally {
    client.release();
  }
  return getCreatorProfile(userId);
}

module.exports = {
  createProfileFor,
  createBusinessProfile,
  createCreatorProfile,
  getBusinessProfile,
  getCreatorProfile,
  updateBusinessProfile,
  updateCreatorProfile,
};
