import { describe, it, expect } from "vitest"
import {
  DEFAULT_BUSINESS_HOURS,
  parseBusinessDays,
  normalizeBusinessHours,
  getDayHours,
  generateTimeSlots,
  formatBusinessHoursSummary,
  isDayOpen,
  toSettingsPayload
} from "../src/lib/businessHours.js"

describe("businessHours helper", () => {
  it("normalizes default settings cleanly", () => {
    const norm = normalizeBusinessHours({})
    expect(norm).toEqual(DEFAULT_BUSINESS_HOURS)
    expect(formatBusinessHoursSummary(norm)).toBe(
      "Seg - Sex: 09:00 às 20:00 • Sáb: 08:00 às 19:00"
    )
  })

  it("parses comma-separated and JSON business_days strings", () => {
    expect(parseBusinessDays("1,2,3,4,5")).toEqual([1, 2, 3, 4, 5])
    expect(parseBusinessDays("[1,3,5,6]")).toEqual([1, 3, 5, 6])
    expect(parseBusinessDays("")).toEqual([])
  })

  it("respects closed days for online booking but keeps them open for staff", () => {
    const cfg = normalizeBusinessHours({
      business_days: "2,3,4,5,6", // Segunda (1) e Domingo (0) fechados
      weekday_open_time: "09:30",
      weekday_close_time: "19:30",
      weekend_open_time: "08:00",
      weekend_close_time: "18:00"
    })

    // 2026-12-21 é Segunda-feira (dow = 1)
    expect(isDayOpen("2026-12-21", cfg)).toBe(false)
    expect(generateTimeSlots("2026-12-21", cfg, false)).toEqual([])
    const staffMonday = generateTimeSlots("2026-12-21", cfg, true)
    expect(staffMonday[0]).toBe("09:30")
    // 19:30 + 3h = 22:30 -> último slot é 22:00
    expect(staffMonday[staffMonday.length - 1]).toBe("22:00")
  })

  it("uses weekend schedule for Saturday and Sunday with +2h staff extension", () => {
    const cfg = normalizeBusinessHours({
      business_days: "1,2,3,4,5,6,0",
      weekday_open_time: "09:00",
      weekday_close_time: "20:00",
      weekend_open_time: "08:30",
      weekend_close_time: "17:30"
    })

    // 2026-12-26 é Sábado (dow = 6), 2026-12-27 é Domingo (dow = 0)
    const satClient = getDayHours("2026-12-26", cfg, false)
    expect(satClient.openTime).toBe("08:30")
    expect(satClient.effectiveCloseTime).toBe("17:30")

    const sunClient = getDayHours("2026-12-27", cfg, false)
    expect(sunClient.isOpen).toBe(true)
    expect(sunClient.openTime).toBe("08:30")
    expect(sunClient.effectiveCloseTime).toBe("17:30")

    const satStaff = getDayHours("2026-12-26", cfg, true)
    expect(satStaff.effectiveCloseTime).toBe("19:30")

    expect(formatBusinessHoursSummary(cfg)).toBe(
      "Seg - Sex: 09:00 às 20:00 • Sáb - Dom: 08:30 às 17:30"
    )
  })

  it("serializes to Supabase settings payload format", () => {
    const payload = toSettingsPayload({
      businessDays: [1, 2, 3, 4, 5, 6],
      weekdayOpen: "08:30",
      weekdayClose: "19:30",
      weekendOpen: "08:00",
      weekendClose: "16:00"
    })

    expect(payload).toEqual({
      business_days: "1,2,3,4,5,6",
      weekday_open_time: "08:30",
      weekday_close_time: "19:30",
      weekend_open_time: "08:00",
      weekend_close_time: "16:00",
      shop_open_hours: "Seg - Sex: 08:30 às 19:30 • Sáb: 08:00 às 16:00"
    })
  })
})
