import { useState, useMemo } from 'react'
import { useYears, useEvents, useRounds, useCategories, useGroups, useResults } from './hooks/useClimbingData'
import { FilterPanel } from './components/FilterPanel'
import { ScoringConfigPanel } from './components/ScoringConfig'
import { ResultsTable } from './components/ResultsTable'
import { computeResults } from './utils/scoring'
import type { ScoringConfig } from './utils/scoring'

const DEFAULT_CONFIG: ScoringConfig = { topPts: 25, zonePts: 10, penalty: -0.1 }

export default function App() {
  const [year, setYear] = useState('')
  const [event, setEvent] = useState('')
  const [round, setRound] = useState('')
  const [category, setCategory] = useState('')
  const [group, setGroup] = useState('all')
  const [scoringConfig, setScoringConfig] = useState<ScoringConfig>(DEFAULT_CONFIG)

  const years = useYears()
  const events = useEvents(year ? parseInt(year) : null)
  const rounds = useRounds(event || null)
  const categories = useCategories(event || null, round || null)
  const groups = useGroups(event || null, round || null, category || null)
  const { rows, fetching } = useResults(event || null, round || null, category || null, group)

  const results = useMemo(
    () => (rows.length > 0 ? computeResults(rows, scoringConfig) : []),
    [rows, scoringConfig]
  )

  return (
    <div className="min-h-screen bg-slate-50">
      <header className="bg-white border-b border-slate-200 px-6 py-4">
        <div className="w-2/3 mx-auto flex items-center gap-3">
          <span className="text-2xl">🧗</span>
          <div>
            <h1 className="text-lg font-bold text-slate-900 leading-none">World Climbing Results</h1>
            <p className="text-xs text-slate-500 mt-0.5">IFSC Boulder — Custom Scoring Explorer</p>
          </div>
        </div>
      </header>

      <main className="w-2/3 mx-auto px-6 py-6 flex flex-col gap-4">
        <div className="grid grid-cols-2 gap-4">
          <div className="bg-white rounded-lg border border-slate-200 shadow-sm px-5 py-4">
            <FilterPanel
              years={years}
              events={events}
              rounds={rounds}
              categories={categories}
              groups={groups}
              year={year}
              event={event}
              round={round}
              category={category}
              group={group}
              onYear={setYear}
              onEvent={setEvent}
              onRound={setRound}
              onCategory={setCategory}
              onGroup={setGroup}
            />
          </div>
          <div className="bg-white rounded-lg border border-slate-200 shadow-sm px-5 py-4">
            <ScoringConfigPanel config={scoringConfig} onChange={setScoringConfig} />
          </div>
        </div>

        <ResultsTable results={results} loading={fetching} />
      </main>
    </div>
  )
}
