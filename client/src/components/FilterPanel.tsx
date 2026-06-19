import { useLayoutEffect, useEffect, useRef } from 'react'

interface SelectProps {
  label: string
  value: string
  options: (string | number)[]
  onChange: (v: string) => void
  disabled?: boolean
  placeholder?: string
  allLabel?: string
}

function Select({ label, value, options, onChange, disabled, placeholder, allLabel }: SelectProps) {
  const selectRef = useRef<HTMLSelectElement>(null)

  useLayoutEffect(() => {
    const el = selectRef.current
    if (!el) return
    el.style.width = 'auto'
    const w = el.offsetWidth
    el.style.width = `${w}px`
  }, [options, placeholder, allLabel])

  return (
    <div className="flex flex-col gap-1">
      <label className="text-xs font-semibold text-slate-500 uppercase tracking-wide">{label}</label>
      <select
        ref={selectRef}
        value={value}
        onChange={e => onChange(e.target.value)}
        disabled={disabled || options.length === 0}
        className="border border-slate-300 rounded-md px-3 py-2 text-sm bg-white text-slate-800 focus:outline-none focus:ring-2 focus:ring-blue-500 disabled:opacity-40 disabled:cursor-not-allowed"
      >
        <option value={allLabel !== undefined ? 'all' : ''}>{allLabel ?? placeholder ?? `Select ${label}`}</option>
        {options.map(o => (
          <option key={o} value={String(o)}>{String(o)}</option>
        ))}
      </select>
    </div>
  )
}

interface FilterPanelProps {
  years: number[]
  events: string[]
  rounds: string[]
  categories: string[]
  groups: string[]
  year: string
  event: string
  round: string
  category: string
  group: string
  onYear: (v: string) => void
  onEvent: (v: string) => void
  onRound: (v: string) => void
  onCategory: (v: string) => void
  onGroup: (v: string) => void
}

export function FilterPanel({
  years, events, rounds, categories, groups,
  year, event, round, category, group,
  onYear, onEvent, onRound, onCategory, onGroup,
}: FilterPanelProps) {
  // Auto-fill when only one option is available
  useEffect(() => {
    if (years.length === 1 && !year) onYear(String(years[0]))
  }, [years, year, onYear])

  useEffect(() => {
    if (events.length === 1 && !event) onEvent(String(events[0]))
  }, [events, event, onEvent])

  useEffect(() => {
    if (rounds.length === 1 && !round) onRound(String(rounds[0]))
  }, [rounds, round, onRound])

  useEffect(() => {
    if (categories.length === 1 && !category) onCategory(String(categories[0]))
  }, [categories, category, onCategory])

  return (
    <div className="flex flex-wrap gap-4 items-end">
      <Select label="Year" value={year} options={years}
        onChange={v => { onYear(v); onEvent(''); onRound(''); onCategory(''); onGroup('all') }} />
      <Select label="Event" value={event} options={events}
        onChange={v => { onEvent(v); onRound(''); onCategory(''); onGroup('all') }} disabled={!year} />
      <Select label="Round" value={round} options={rounds}
        onChange={v => { onRound(v); onCategory(''); onGroup('all') }} disabled={!event} />
      <Select label="Category" value={category} options={categories}
        onChange={v => { onCategory(v); onGroup('all') }} disabled={!round} />
      {groups.length > 1 && (
        <Select label="Group" value={group} options={groups}
          onChange={onGroup} disabled={!category} allLabel="All Groups" />
      )}
    </div>
  )
}
