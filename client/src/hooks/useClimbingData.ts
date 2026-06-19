import { useEffect, useState } from 'react'

export interface RawRow {
  athlete_name: string
  group: string | null
  points_rank: number
  total_original_score: number
  b1: string | null; b2: string | null; b3: string | null
  b4: string | null; b5: string | null
  b1_original_score: number | null; b2_original_score: number | null
  b3_original_score: number | null; b4_original_score: number | null
  b5_original_score: number | null
}

async function apiFetch<T>(url: string): Promise<T> {
  const res = await fetch(url)
  if (!res.ok) throw new Error(await res.text())
  return res.json()
}

export function useYears() {
  const [years, setYears] = useState<number[]>([])
  useEffect(() => {
    apiFetch<number[]>('/api/years').then(setYears).catch(console.error)
  }, [])
  return years
}

export function useEvents(year: number | null) {
  const [events, setEvents] = useState<string[]>([])
  useEffect(() => {
    if (year == null) { setEvents([]); return }
    apiFetch<string[]>(`/api/events?year=${year}`).then(setEvents).catch(console.error)
  }, [year])
  return events
}

export function useRounds(event: string | null) {
  const [rounds, setRounds] = useState<string[]>([])
  useEffect(() => {
    if (!event) { setRounds([]); return }
    apiFetch<string[]>(`/api/rounds?event=${encodeURIComponent(event)}`).then(setRounds).catch(console.error)
  }, [event])
  return rounds
}

export function useCategories(event: string | null, round: string | null) {
  const [categories, setCategories] = useState<string[]>([])
  useEffect(() => {
    if (!event || !round) { setCategories([]); return }
    apiFetch<string[]>(`/api/categories?event=${encodeURIComponent(event)}&round=${encodeURIComponent(round)}`)
      .then(setCategories).catch(console.error)
  }, [event, round])
  return categories
}

export function useGroups(event: string | null, round: string | null, category: string | null) {
  const [groups, setGroups] = useState<string[]>([])
  useEffect(() => {
    if (!event || !round || !category) { setGroups([]); return }
    apiFetch<string[]>(
      `/api/groups?event=${encodeURIComponent(event)}&round=${encodeURIComponent(round)}&category=${encodeURIComponent(category)}`
    ).then(setGroups).catch(console.error)
  }, [event, round, category])
  return groups
}

export function useResults(
  event: string | null,
  round: string | null,
  category: string | null,
  group: string | null,
) {
  const [rows, setRows] = useState<RawRow[]>([])
  const [fetching, setFetching] = useState(false)
  useEffect(() => {
    if (!event || !round || !category) { setRows([]); return }
    setFetching(true)
    const groupParam = group && group !== 'all' ? `&group=${encodeURIComponent(group)}` : ''
    apiFetch<RawRow[]>(
      `/api/results?event=${encodeURIComponent(event)}&round=${encodeURIComponent(round)}&category=${encodeURIComponent(category)}${groupParam}`
    ).then(data => { setRows(data); setFetching(false) })
      .catch(e => { console.error(e); setFetching(false) })
  }, [event, round, category, group])
  return { rows, fetching }
}
