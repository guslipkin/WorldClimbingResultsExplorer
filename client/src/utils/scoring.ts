export interface BoulderScore {
  tops: number
  topAttempts: number
  zones: number
  zoneAttempts: number
}

export interface ScoringConfig {
  topPts: number
  zonePts: number
  penalty: number
}

export interface AthleteResult {
  athleteName: string
  group: string | null
  originalRank: number
  totalOriginalScore: number
  boulders: (string | null)[]
  boulderOriginalScores: (number | null)[]
  // computed
  boulderNewScores: number[]
  totalNewScore: number
  newRank: number
  rankChange: number
}

// Parse IFSC boulder score string into structured data.
// Formats: "T1z1" (new), "1T1z" (old), "z2" / "2z" (zone only), "0" (no score)
export function parseBoulderScore(s: string | null): BoulderScore {
  if (!s || s === '0') return { tops: 0, topAttempts: 0, zones: 0, zoneAttempts: 0 }

  // New format: T{topTries}z{zoneTries}
  let m = s.match(/^T(\d+)z(\d+)$/)
  if (m) {
    const ta = parseInt(m[1]); const za = parseInt(m[2])
    return { tops: 1, topAttempts: ta, zones: 1, zoneAttempts: za }
  }

  // Old format: {topTries}T{zoneTries}z
  m = s.match(/^(\d+)T(\d+)z$/)
  if (m) {
    const ta = parseInt(m[1]); const za = parseInt(m[2])
    return { tops: 1, topAttempts: ta, zones: 1, zoneAttempts: za }
  }

  // Zone only new: z{tries}
  m = s.match(/^z(\d+)$/)
  if (m) return { tops: 0, topAttempts: 0, zones: 1, zoneAttempts: parseInt(m[1]) }

  // Zone only old: {tries}z
  m = s.match(/^(\d+)z$/)
  if (m) return { tops: 0, topAttempts: 0, zones: 1, zoneAttempts: parseInt(m[1]) }

  return { tops: 0, topAttempts: 0, zones: 0, zoneAttempts: 0 }
}

export function scoreBounder(s: string | null, cfg: ScoringConfig): number {
  const { tops, topAttempts, zones, zoneAttempts } = parseBoulderScore(s)
  // penalty is stored as a negative number (e.g. -0.1), so we add it
  if (tops > 0) return cfg.topPts + (topAttempts - 1) * cfg.penalty
  if (zones > 0) return cfg.zonePts + (zoneAttempts - 1) * cfg.penalty
  return 0
}

// Rank a list of scores (desc); tied scores share the minimum rank.
// Returns a map from score value → rank.
function rankByTotalScore(scores: number[]): Map<number, number> {
  const indexed = scores.map((score, i) => ({ score, i }))
  indexed.sort((a, b) => b.score - a.score)

  const rawRanks = new Array(scores.length).fill(0)
  for (let pos = 0; pos < indexed.length; pos++) {
    rawRanks[indexed[pos].i] = pos + 1
  }

  const minByScore = new Map<number, number>()
  for (let i = 0; i < scores.length; i++) {
    const s = scores[i]
    minByScore.set(s, Math.min(minByScore.get(s) ?? Infinity, rawRanks[i]))
  }
  return minByScore
}

export function computeResults(rows: import('../hooks/useClimbingData').RawRow[], cfg: ScoringConfig): AthleteResult[] {
  const results: AthleteResult[] = rows.map(row => {
    const boulders: (string | null)[] = [row.b1, row.b2, row.b3, row.b4, row.b5]
    const boulderOriginalScores: (number | null)[] = [
      row.b1_original_score, row.b2_original_score, row.b3_original_score,
      row.b4_original_score, row.b5_original_score,
    ]
    const boulderNewScores = boulders.map(b => scoreBounder(b, cfg))
    const totalNewScore = boulderNewScores.reduce((a, b) => a + b, 0)

    return {
      athleteName: row.athlete_name,
      group: row.group,
      originalRank: row.points_rank,
      totalOriginalScore: row.total_original_score,
      boulders,
      boulderOriginalScores,
      boulderNewScores,
      totalNewScore,
      newRank: 0,
      rankChange: 0,
    }
  })

  const newRankMap = rankByTotalScore(results.map(r => r.totalNewScore))

  for (const r of results) {
    r.newRank    = newRankMap.get(r.totalNewScore)!
    r.rankChange = r.originalRank - r.newRank
  }

  return results
}

// Returns which boulder indices (0-based) have any data across all rows
export function activeBoulderIndices(results: AthleteResult[]): number[] {
  const active: boolean[] = [false, false, false, false, false, false]
  for (const r of results) {
    for (let i = 0; i < r.boulders.length; i++) {
      if (r.boulders[i] && r.boulders[i] !== '0') active[i] = true
    }
  }
  return active.map((a, i) => (a ? i : -1)).filter(i => i >= 0)
}
