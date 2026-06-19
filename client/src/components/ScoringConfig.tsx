import type { ScoringConfig } from '../utils/scoring'

interface Props {
  config: ScoringConfig
  onChange: (cfg: ScoringConfig) => void
}

function NumInput({ label, value, onChange }: { label: string; value: number; onChange: (v: number) => void }) {
  return (
    <div className="flex flex-col gap-1">
      <label className="text-xs font-semibold text-slate-500 uppercase tracking-wide">{label}</label>
      <input
        type="number"
        step="0.1"
        value={value}
        onChange={e => onChange(parseFloat(e.target.value) || 0)}
        className="border border-slate-300 rounded-md px-3 py-2 text-sm bg-white text-slate-800 w-24 focus:outline-none focus:ring-2 focus:ring-blue-500"
      />
    </div>
  )
}

export function ScoringConfigPanel({ config, onChange }: Props) {
  return (
    <div className="flex flex-col gap-3">
      <span className="text-sm font-medium text-slate-700">Custom Scoring</span>
      <div className="flex flex-wrap gap-4">
        <NumInput label="Top points" value={config.topPts} onChange={v => onChange({ ...config, topPts: v })} />
        <NumInput label="Zone points" value={config.zonePts} onChange={v => onChange({ ...config, zonePts: v })} />
        <NumInput label="Penalty / attempt" value={config.penalty} onChange={v => onChange({ ...config, penalty: v })} />
        <div className="flex items-end">
          <button
            onClick={() => onChange({ topPts: 25, zonePts: 10, penalty: -0.1 })}
            className="px-3 py-2 text-xs border border-slate-300 rounded-md text-slate-600 hover:bg-slate-100 transition-colors"
          >
            Reset defaults
          </button>
        </div>
      </div>
    </div>
  )
}
