import {
  useReactTable,
  getCoreRowModel,
  getSortedRowModel,
  flexRender,
  createColumnHelper,
  type SortingState,
} from '@tanstack/react-table'
import { useState, useMemo, useRef, useEffect } from 'react'
import type { AthleteResult } from '../utils/scoring'
import { activeBoulderIndices } from '../utils/scoring'

const fmt2 = (n: number) => n.toFixed(2)

const RANK_TOOLTIP = 'Ranked by total points only. Tied scores share the same rank.'

function InfoTooltip({ text }: { text: string }) {
  return (
    <span className="group relative inline-flex items-center ml-1 cursor-default">
      <span className="text-slate-400 text-xs leading-none select-none">ⓘ</span>
      <span className="pointer-events-none absolute bottom-full left-0 mb-1.5
                       hidden group-hover:block z-20
                       bg-slate-800 text-white text-xs font-normal rounded px-2 py-1.5
                       whitespace-nowrap shadow-lg">
        {text}
        <span className="absolute top-full left-3 border-4 border-transparent border-t-slate-800" />
      </span>
    </span>
  )
}

function RankBadge({ change }: { change: number }) {
  if (change === 0) return <span className="text-slate-400">—</span>
  const positive = change > 0
  return (
    <span className={`inline-flex items-center gap-0.5 font-semibold ${positive ? 'text-emerald-600' : 'text-red-500'}`}>
      {positive ? '▲' : '▼'} {Math.abs(change)}
    </span>
  )
}

interface Props {
  results: AthleteResult[]
  loading: boolean
}

export function ResultsTable({ results, loading }: Props) {
  const [sorting, setSorting] = useState<SortingState>([{ id: 'newRank', desc: false }])
  const activeIdx = useMemo(() => activeBoulderIndices(results), [results])
  const hasGroups = useMemo(() => {
    const seen = new Set(results.map(r => r.group).filter(Boolean))
    return seen.size > 1
  }, [results])

  // Refs for synced dual scrollbars
  const wrapRef = useRef<HTMLDivElement>(null)
  const topBarRef = useRef<HTMLDivElement>(null)
  const topInnerRef = useRef<HTMLDivElement>(null)

  // Keep the top-bar phantom div the same width as the table's scroll width
  useEffect(() => {
    const wrap = wrapRef.current
    const inner = topInnerRef.current
    if (!wrap || !inner) return
    const sync = () => { inner.style.width = `${wrap.scrollWidth}px` }
    sync()
    const ro = new ResizeObserver(sync)
    ro.observe(wrap)
    return () => ro.disconnect()
  })

  const onTopScroll = () => {
    if (wrapRef.current && topBarRef.current)
      wrapRef.current.scrollLeft = topBarRef.current.scrollLeft
  }
  const onBottomScroll = () => {
    if (topBarRef.current && wrapRef.current)
      topBarRef.current.scrollLeft = wrapRef.current.scrollLeft
  }

  // eslint-disable-next-line @typescript-eslint/no-explicit-any
  const columns = useMemo<any[]>(() => {
    const ch = createColumnHelper<AthleteResult>()


    const scoreCols = activeIdx.map(i =>
      ch.accessor((r: AthleteResult) => { const v = r.boulders[i]; return (v == null || v === '0') ? '—' : v }, {
        id: `b${i}_score`,
        header: `B${i + 1}`,
        cell: (info: { getValue: () => unknown }) =>
          <span className="font-mono text-xs">{info.getValue() as string}</span>,
        enableSorting: false,
      })
    )
    const origCols = activeIdx.map(i =>
      ch.accessor((r: AthleteResult) => r.boulderOriginalScores[i], {
        id: `b${i}_orig`,
        header: `B${i + 1}`,
        cell: (info: { getValue: () => unknown }) => {
          const v = info.getValue() as number | null
          return <span className="font-mono text-xs text-slate-500">{v != null ? fmt2(v) : '—'}</span>
        },
        enableSorting: false,
      })
    )
    const newCols = activeIdx.map(i =>
      ch.accessor((r: AthleteResult) => r.boulderNewScores[i], {
        id: `b${i}_new`,
        header: `B${i + 1}`,
        cell: (info: { getValue: () => unknown }) =>
          <span className="font-mono text-xs text-blue-700">{fmt2(info.getValue() as number)}</span>,
        enableSorting: false,
      })
    )

    const groupCol = hasGroups ? [
      ch.accessor('group', {
        header: 'Group',
        cell: (info: { getValue: () => unknown }) =>
          <span className="text-slate-500 font-mono text-xs">{info.getValue() as string}</span>,
        enableSorting: false,
      })
    ] : []

    return [
      ch.accessor('rankChange', {
        header: '±',
        cell: info => <RankBadge change={info.getValue() as number} />,
        sortingFn: (a, b) => b.original.rankChange - a.original.rankChange,
      }),
      ch.accessor('newRank', {
        header: () => <span className="inline-flex items-center">New #<InfoTooltip text={RANK_TOOLTIP} /></span>,
        cell: info => <span className="font-semibold">{info.getValue() as number}</span>,
      }),
      ch.accessor('originalRank', {
        header: () => <span className="inline-flex items-center">Orig #<InfoTooltip text={RANK_TOOLTIP} /></span>,
        cell: info => <span className="text-slate-500">{info.getValue() as number}</span>,
      }),
      ch.accessor('athleteName', {
        header: 'Athlete',
        cell: info => <span className="font-medium">{info.getValue() as string}</span>,
      }),
      ...groupCol,
      // separator before totals
      ch.accessor('totalOriginalScore', {
        header: 'Total Orig',
        cell: info => <span className="font-mono text-slate-600">{fmt2(info.getValue() as number)}</span>,
      }),
      ch.accessor('totalNewScore', {
        header: 'Total New',
        cell: info => <span className="font-mono font-semibold text-blue-700">{fmt2(info.getValue() as number)}</span>,
      }),
      ...scoreCols,
      ...origCols,
      ...newCols,
    ]
  }, [activeIdx, hasGroups])

  const table = useReactTable({
    data: results,
    columns,
    state: { sorting },
    onSortingChange: setSorting,
    getCoreRowModel: getCoreRowModel(),
    getSortedRowModel: getSortedRowModel(),
  })

  if (loading) {
    return (
      <div className="flex items-center justify-center py-16 text-slate-400 text-sm">
        Loading results…
      </div>
    )
  }

  if (results.length === 0) {
    return (
      <div className="flex items-center justify-center py-16 text-slate-400 text-sm">
        Select a year, event, round, and category to see results.
      </div>
    )
  }

  const N = activeIdx.length
  const TOTAL_START = hasGroups ? 5 : 4   // separator: (Group?) Athlete → Total Orig
  const SCORE_START = TOTAL_START + 2
  const ORIG_START  = SCORE_START + N
  const NEW_START   = SCORE_START + 2 * N

  const hasBorder = (ci: number) =>
    ci === TOTAL_START || ci === SCORE_START || ci === ORIG_START || ci === NEW_START

  const groupHeaders = [
    { label: '',               colspan: SCORE_START },
    { label: 'Score',          colspan: N },
    { label: 'Original Points', colspan: N },
    { label: 'New Points',     colspan: N },
  ]

  const borderCls = 'border-l border-l-slate-300'

  return (
    <div className="rounded-lg border border-slate-200 shadow-sm overflow-hidden">
      {/* Top scrollbar mirror */}
      <div
        ref={topBarRef}
        onScroll={onTopScroll}
        className="overflow-x-scroll border-b border-slate-200"
        style={{ height: 12 }}
      >
        <div ref={topInnerRef} style={{ height: 1 }} />
      </div>

      {/* Table */}
      <div ref={wrapRef} onScroll={onBottomScroll} className="overflow-x-auto">
        <table className="w-full text-sm border-collapse">
          <thead>
            <tr className="bg-slate-100 border-b border-slate-300">
              {groupHeaders.map((g, gi) => (
                <th
                  key={gi}
                  colSpan={g.colspan}
                  className={`px-3 py-2 text-xs font-semibold text-slate-600 text-center whitespace-nowrap ${
                    g.label ? borderCls : ''
                  }`}
                >
                  {g.label}
                </th>
              ))}
            </tr>
            {table.getHeaderGroups().map(hg => (
              <tr key={hg.id} className="bg-slate-50 border-b border-slate-200">
                {hg.headers.map((header, hi) => (
                  <th
                    key={header.id}
                    onClick={header.column.getToggleSortingHandler()}
                    className={`px-3 py-2 text-left text-xs font-semibold text-slate-600 whitespace-nowrap select-none ${
                      header.column.getCanSort() ? 'cursor-pointer hover:bg-slate-100' : ''
                    } ${hasBorder(hi) ? borderCls : ''}`}
                  >
                    {flexRender(header.column.columnDef.header, header.getContext())}
                    {header.column.getIsSorted() === 'asc' && ' ↑'}
                    {header.column.getIsSorted() === 'desc' && ' ↓'}
                  </th>
                ))}
              </tr>
            ))}
          </thead>
          <tbody>
            {table.getRowModel().rows.map((row, ri) => (
              <tr key={row.id} className={ri % 2 === 0 ? 'bg-white' : 'bg-slate-50/50'}>
                {row.getVisibleCells().map((cell, ci) => (
                  <td
                    key={cell.id}
                    className={`px-3 py-2 border-b border-b-slate-100 whitespace-nowrap ${
                      hasBorder(ci) ? borderCls : ''
                    }`}
                  >
                    {flexRender(cell.column.columnDef.cell, cell.getContext())}
                  </td>
                ))}
              </tr>
            ))}
          </tbody>
        </table>
      </div>
    </div>
  )
}
