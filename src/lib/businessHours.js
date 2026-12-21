// Helper centralizado para dias úteis e horários de funcionamento da barbearia.
// Fonte única de verdade no frontend (usado por Configuracoes, Home, Agendar, Agenda, AgendaGrid e CEventCalendar2).

export const DEFAULT_BUSINESS_HOURS = {
  businessDays: [1, 2, 3, 4, 5, 6], // 0=Dom, 1=Seg, 2=Ter, 3=Qua, 4=Qui, 5=Sex, 6=Sáb
  weekdayOpen: "09:00",
  weekdayClose: "20:00",
  weekendOpen: "08:00",
  weekendClose: "19:00"
}

export const WEEK_DAYS_META = [
  { id: 1, short: "Seg", full: "Segunda" },
  { id: 2, short: "Ter", full: "Terça" },
  { id: 3, short: "Qua", full: "Quarta" },
  { id: 4, short: "Qui", full: "Quinta" },
  { id: 5, short: "Sex", full: "Sexta" },
  { id: 6, short: "Sáb", full: "Sábado" },
  { id: 0, short: "Dom", full: "Domingo" }
]

const SHORT_NAME_BY_DOW = {
  0: "Dom",
  1: "Seg",
  2: "Ter",
  3: "Qua",
  4: "Qui",
  5: "Sex",
  6: "Sáb"
}

export const FULL_NAME_BY_DOW = {
  0: "Domingo",
  1: "Segunda-feira",
  2: "Terça-feira",
  3: "Quarta-feira",
  4: "Quinta-feira",
  5: "Sexta-feira",
  6: "Sábado"
}

export const STAFF_WEEKDAY_EXTRA_MINUTES = 180 // +3h nos dias úteis (ex: 20:00 -> 23:00)
export const STAFF_WEEKEND_EXTRA_MINUTES = 120 // +2h no fim de semana (ex: 19:00 -> 21:00)

export function isValidTimeString(value) {
  if (typeof value !== "string") return false
  const match = value.trim().match(/^(\d{1,2}):(\d{2})$/)
  if (!match) return false
  const h = Number(match[1])
  const m = Number(match[2])
  if (h === 24 && m === 0) return true
  return h >= 0 && h <= 23 && m >= 0 && m <= 59
}

export function timeToMinutes(timeStr, fallback = 0) {
  if (!isValidTimeString(timeStr)) return fallback
  const [h, m] = timeStr.trim().split(":").map(Number)
  return h * 60 + m
}

export function minutesToTime(totalMinutes) {
  const clamped = Math.max(0, Math.min(24 * 60, Math.round(totalMinutes)))
  const h = String(Math.floor(clamped / 60)).padStart(2, "0")
  const m = String(clamped % 60).padStart(2, "0")
  return `${h}:${m}`
}

export function parseBusinessDays(raw) {
  if (Array.isArray(raw)) {
    const valid = [...new Set(raw.map(Number).filter(n => Number.isInteger(n) && n >= 0 && n <= 6))]
    return valid
  }
  if (typeof raw === "string") {
    const trimmed = raw.trim()
    if (!trimmed) return []
    try {
      if (trimmed.startsWith("[")) {
        const parsed = JSON.parse(trimmed)
        if (Array.isArray(parsed)) {
          return [...new Set(parsed.map(Number).filter(n => Number.isInteger(n) && n >= 0 && n <= 6))]
        }
      }
    } catch {
      // Fallback para lista separada por vírgula
    }
    return [...new Set(
      trimmed
        .split(",")
        .map(s => s.trim())
        .filter(s => s !== "")
        .map(Number)
        .filter(n => Number.isInteger(n) && n >= 0 && n <= 6)
    )]
  }
  return [...DEFAULT_BUSINESS_HOURS.businessDays]
}

export function normalizeBusinessHours(raw = {}) {
  const businessDays = raw.business_days !== undefined
    ? parseBusinessDays(raw.business_days)
    : raw.businessDays !== undefined
      ? parseBusinessDays(raw.businessDays)
      : [...DEFAULT_BUSINESS_HOURS.businessDays]

  const weekdayOpen = isValidTimeString(raw.weekday_open_time || raw.weekdayOpen)
    ? (raw.weekday_open_time || raw.weekdayOpen).trim().padStart(5, "0")
    : DEFAULT_BUSINESS_HOURS.weekdayOpen

  const weekdayClose = isValidTimeString(raw.weekday_close_time || raw.weekdayClose)
    ? (raw.weekday_close_time || raw.weekdayClose).trim().padStart(5, "0")
    : DEFAULT_BUSINESS_HOURS.weekdayClose

  const weekendOpen = isValidTimeString(raw.weekend_open_time || raw.weekendOpen)
    ? (raw.weekend_open_time || raw.weekendOpen).trim().padStart(5, "0")
    : DEFAULT_BUSINESS_HOURS.weekendOpen

  const weekendClose = isValidTimeString(raw.weekend_close_time || raw.weekendClose)
    ? (raw.weekend_close_time || raw.weekendClose).trim().padStart(5, "0")
    : DEFAULT_BUSINESS_HOURS.weekendClose

  return {
    businessDays,
    weekdayOpen,
    weekdayClose,
    weekendOpen,
    weekendClose
  }
}

export function getCachedBusinessHours() {
  try {
    return normalizeBusinessHours({
      business_days: localStorage.getItem("businessDays") ?? undefined,
      weekday_open_time: localStorage.getItem("weekdayOpenTime") ?? undefined,
      weekday_close_time: localStorage.getItem("weekdayCloseTime") ?? undefined,
      weekend_open_time: localStorage.getItem("weekendOpenTime") ?? undefined,
      weekend_close_time: localStorage.getItem("weekendCloseTime") ?? undefined
    })
  } catch {
    return { ...DEFAULT_BUSINESS_HOURS, businessDays: [...DEFAULT_BUSINESS_HOURS.businessDays] }
  }
}

export function saveCachedBusinessHours(config) {
  const norm = normalizeBusinessHours(config)
  const summary = formatBusinessHoursSummary(norm)
  try {
    localStorage.setItem("businessDays", norm.businessDays.join(","))
    localStorage.setItem("weekdayOpenTime", norm.weekdayOpen)
    localStorage.setItem("weekdayCloseTime", norm.weekdayClose)
    localStorage.setItem("weekendOpenTime", norm.weekendOpen)
    localStorage.setItem("weekendCloseTime", norm.weekendClose)
    localStorage.setItem("shopOpenHours", summary)
  } catch {
    // ignorar erro de storage em ambiente restrito
  }
  return { ...norm, summary }
}

export function toSettingsPayload(config) {
  const norm = normalizeBusinessHours(config)
  return {
    business_days: norm.businessDays.join(","),
    weekday_open_time: norm.weekdayOpen,
    weekday_close_time: norm.weekdayClose,
    weekend_open_time: norm.weekendOpen,
    weekend_close_time: norm.weekendClose,
    shop_open_hours: formatBusinessHoursSummary(norm)
  }
}

export function getDayOfWeekFromDate(dateOrString) {
  if (dateOrString === null || dateOrString === undefined || dateOrString === "") return null
  if (typeof dateOrString === "number" && dateOrString >= 0 && dateOrString <= 6) return dateOrString
  if (dateOrString instanceof Date && !isNaN(dateOrString)) return dateOrString.getDay()
  if (typeof dateOrString === "string") {
    const parts = dateOrString.split("T")[0].split("-").map(Number)
    if (parts.length === 3 && parts.every(n => !isNaN(n))) {
      return new Date(parts[0], parts[1] - 1, parts[2]).getDay()
    }
  }
  return null
}

export function isWeekendDay(dayOfWeek) {
  return dayOfWeek === 0 || dayOfWeek === 6
}

export function isDayOpen(dateOrString, config = DEFAULT_BUSINESS_HOURS) {
  const dow = getDayOfWeekFromDate(dateOrString)
  if (dow === null) return false
  const norm = normalizeBusinessHours(config)
  return norm.businessDays.includes(dow)
}

export function getDayHours(dateOrString, config = DEFAULT_BUSINESS_HOURS, isStaff = false) {
  const dow = getDayOfWeekFromDate(dateOrString)
  if (dow === null) return null

  const norm = normalizeBusinessHours(config)
  const weekend = isWeekendDay(dow)
  const open = norm.businessDays.includes(dow)

  const openTime = weekend ? norm.weekendOpen : norm.weekdayOpen
  const closeTime = weekend ? norm.weekendClose : norm.weekdayClose
  const openMinutes = timeToMinutes(openTime, weekend ? 8 * 60 : 9 * 60)
  const closeMinutes = timeToMinutes(closeTime, weekend ? 19 * 60 : 20 * 60)

  const extra = isStaff
    ? (weekend ? STAFF_WEEKEND_EXTRA_MINUTES : STAFF_WEEKDAY_EXTRA_MINUTES)
    : 0
  const effectiveCloseMinutes = Math.min(24 * 60, closeMinutes + extra)
  const effectiveCloseTime = minutesToTime(effectiveCloseMinutes)

  return {
    dayOfWeek: dow,
    dayName: FULL_NAME_BY_DOW[dow] || "",
    isOpen: open,
    isWeekend: weekend,
    openTime,
    closeTime,
    openMinutes,
    closeMinutes,
    effectiveCloseTime,
    effectiveCloseMinutes
  }
}

export function generateTimeSlots(dateOrString, config = DEFAULT_BUSINESS_HOURS, isStaff = false) {
  const info = getDayHours(dateOrString, config, isStaff)
  if (!info) return []
  if (!isStaff && !info.isOpen) return []

  const slots = []
  for (let mins = info.openMinutes; mins < info.effectiveCloseMinutes; mins += 30) {
    slots.push(minutesToTime(mins))
  }
  return slots
}

function formatDayGroupLabel(daysInOrder) {
  if (!daysInOrder.length) return ""
  // Ordena na ordem Seg(1)..Sex(5), Sáb(6), Dom(0)
  const order = [1, 2, 3, 4, 5, 6, 0]
  const sorted = [...daysInOrder].sort((a, b) => order.indexOf(a) - order.indexOf(b))

  const ranges = []
  let start = 0
  while (start < sorted.length) {
    let end = start
    while (
      end + 1 < sorted.length &&
      order.indexOf(sorted[end + 1]) === order.indexOf(sorted[end]) + 1
    ) {
      end++
    }
    if (end > start) {
      ranges.push(`${SHORT_NAME_BY_DOW[sorted[start]]} - ${SHORT_NAME_BY_DOW[sorted[end]]}`)
    } else {
      ranges.push(SHORT_NAME_BY_DOW[sorted[start]])
    }
    start = end + 1
  }
  return ranges.join(", ")
}

export function formatBusinessHoursSummary(config = DEFAULT_BUSINESS_HOURS) {
  const norm = normalizeBusinessHours(config)
  const weekdays = [1, 2, 3, 4, 5].filter(d => norm.businessDays.includes(d))
  const weekend = [6, 0].filter(d => norm.businessDays.includes(d))

  const parts = []
  if (weekdays.length > 0) {
    parts.push(`${formatDayGroupLabel(weekdays)}: ${norm.weekdayOpen} às ${norm.weekdayClose}`)
  }
  if (weekend.length > 0) {
    parts.push(`${formatDayGroupLabel(weekend)}: ${norm.weekendOpen} às ${norm.weekendClose}`)
  }

  return parts.length > 0 ? parts.join(" • ") : "Fechado"
}

export function getHalfHourOptions(startHour = 6, endHour = 23) {
  const options = []
  for (let h = startHour; h <= endHour; h++) {
    const hStr = String(h).padStart(2, "0")
    options.push(`${hStr}:00`)
    options.push(`${hStr}:30`)
  }
  return options
}
