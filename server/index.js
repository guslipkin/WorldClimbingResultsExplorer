const express = require('express')
const path = require('path')
const { DuckDBInstance } = require('@duckdb/node-api')

const app = express()
const PORT = process.env.PORT || 3000
const PUBLIC = path.join(__dirname, 'public')
const DB_PATH = process.env.DB_PATH || path.join(__dirname, 'data.duckdb')

const ROUND_ORDER = ['Final', 'Semi-Final', 'Qualification']

let conn = null
async function getConn() {
  if (conn) return conn
  const instance = await DuckDBInstance.create(DB_PATH, { access_mode: 'READ_ONLY' })
  conn = await instance.connect()
  return conn
}

// Convert BigInt values (e.g. from YEAR()) to plain numbers for JSON serialization
function sanitize(rows) {
  return rows.map(row =>
    Object.fromEntries(
      Object.entries(row).map(([k, v]) => [k, typeof v === 'bigint' ? Number(v) : v])
    )
  )
}

async function run(sql, bindings = []) {
  const c = await getConn()
  const stmt = await c.prepare(sql)
  for (let i = 0; i < bindings.length; i++) {
    const v = bindings[i]
    if (typeof v === 'number' && Number.isInteger(v)) stmt.bindInteger(i + 1, v)
    else if (typeof v === 'number') stmt.bindDouble(i + 1, v)
    else stmt.bindVarchar(i + 1, String(v))
  }
  const reader = await stmt.runAndReadAll()
  return sanitize(reader.getRowObjects())
}

// --- API ---

app.get('/api/years', async (_req, res, next) => {
  try {
    const rows = await run(
      'SELECT DISTINCT YEAR(start_date) AS yr FROM boulder_results ORDER BY yr DESC'
    )
    res.json(rows.map(r => r.yr).filter(y => y != null))
  } catch (e) { next(e) }
})

app.get('/api/events', async (req, res, next) => {
  const year = parseInt(req.query.year)
  if (!year) return res.status(400).json({ error: 'year required' })
  try {
    const rows = await run(
      'SELECT event_name FROM boulder_results WHERE YEAR(start_date) = $1 GROUP BY event_name ORDER BY MIN(start_date) DESC',
      [year]
    )
    res.json(rows.map(r => r.event_name))
  } catch (e) { next(e) }
})

app.get('/api/rounds', async (req, res, next) => {
  const { event } = req.query
  if (!event) return res.status(400).json({ error: 'event required' })
  try {
    const rows = await run(
      'SELECT DISTINCT round FROM boulder_results WHERE event_name = $1',
      [event]
    )
    const sorted = rows.map(r => r.round).sort((a, b) => {
      const ai = ROUND_ORDER.indexOf(a), bi = ROUND_ORDER.indexOf(b)
      return (ai === -1 ? 999 : ai) - (bi === -1 ? 999 : bi)
    })
    res.json(sorted)
  } catch (e) { next(e) }
})

app.get('/api/categories', async (req, res, next) => {
  const { event, round } = req.query
  if (!event || !round) return res.status(400).json({ error: 'event and round required' })
  try {
    const rows = await run(
      'SELECT DISTINCT category FROM boulder_results WHERE event_name = $1 AND round = $2 ORDER BY category',
      [event, round]
    )
    res.json(rows.map(r => r.category))
  } catch (e) { next(e) }
})

app.get('/api/groups', async (req, res, next) => {
  const { event, round, category } = req.query
  if (!event || !round || !category) return res.status(400).json({ error: 'event, round, category required' })
  try {
    const rows = await run(
      `SELECT DISTINCT "group" FROM boulder_results
       WHERE event_name = $1 AND round = $2 AND category = $3
       AND "group" IS NOT NULL
       ORDER BY "group"`,
      [event, round, category]
    )
    res.json(rows.map(r => r.group))
  } catch (e) { next(e) }
})

app.get('/api/results', async (req, res, next) => {
  const { event, round, category, group } = req.query
  if (!event || !round || !category) return res.status(400).json({ error: 'event, round, category required' })
  const filterGroup = group && group !== 'all'
  try {
    const rows = await run(
      `WITH ranked AS (
         SELECT athlete_name, "group", total_original_score,
                RANK() OVER (ORDER BY total_original_score DESC) AS points_rank,
                b1, b2, b3, b4, b5,
                b1_original_score, b2_original_score, b3_original_score,
                b4_original_score, b5_original_score
         FROM boulder_results
         WHERE event_name = $1 AND round = $2 AND category = $3
       )
       SELECT * FROM ranked${filterGroup ? ' WHERE "group" = $4' : ''}
       ORDER BY points_rank`,
      filterGroup ? [event, round, category, group] : [event, round, category]
    )
    res.json(rows)
  } catch (e) { next(e) }
})

// --- Static + SPA fallback ---

app.use(express.static(PUBLIC))

app.use((_req, res) => {
  res.sendFile(path.join(PUBLIC, 'index.html'))
})

// eslint-disable-next-line no-unused-vars
app.use((err, _req, res, _next) => {
  console.error(err)
  res.status(500).json({ error: String(err) })
})

app.listen(PORT, () => {
  console.log(`Listening on http://0.0.0.0:${PORT}`)
})
