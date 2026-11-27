//
//  OrefEngine.swift
//  OrefAlgorithm
//
//  Loop-facing API over the OpenAPS (oref) algorithm as implemented natively in Trio.
//  Inputs and outputs are plain values so Loop never depends on Trio's model types.
//
//  The run mirrors what Trio does each cycle:
//    profile → autosens (8 h and 24 h, the more conservative wins) → IOB → meal/COB → determine-basal
//

import Foundation

// MARK: - Inputs

public struct OrefGlucose: Equatable {
    public let date: Date
    public let mgdl: Double
    public init(date: Date, mgdl: Double) { self.date = date; self.mgdl = mgdl }
}

public struct OrefDose: Equatable {
    public enum Kind: Equatable { case tempBasal, bolus, suspend, resume }
    public let kind: Kind
    public let start: Date
    public let end: Date
    /// U/h for temp basals.
    public let rate: Double?
    /// Units for boluses.
    public let units: Double?
    /// Automatic (Loop- or oref-issued) bolus → treated as an SMB.
    public let automatic: Bool
    public init(kind: Kind, start: Date, end: Date, rate: Double? = nil, units: Double? = nil, automatic: Bool = false) {
        self.kind = kind; self.start = start; self.end = end; self.rate = rate; self.units = units; self.automatic = automatic
    }
}

public struct OrefCarb: Equatable {
    public let date: Date
    public let grams: Double
    public init(date: Date, grams: Double) { self.date = date; self.grams = grams }
}

/// A daily schedule entry starting `startMinutes` after midnight.
public struct OrefScheduleEntry: Equatable {
    public let startMinutes: Int
    public let value: Double
    public init(startMinutes: Int, value: Double) { self.startMinutes = startMinutes; self.value = value }
}

public struct OrefTargetEntry: Equatable {
    public let startMinutes: Int
    public let low: Double
    public let high: Double
    public init(startMinutes: Int, low: Double, high: Double) { self.startMinutes = startMinutes; self.low = low; self.high = high }
}

public struct OrefSettings: Equatable {
    public enum Insulin: Equatable { case rapidActing, ultraRapid }
    public var maxBasal: Double
    public var maxBolus: Double
    /// Max insulin on board the algorithm may build up (oref max_iob).
    public var maxIOB: Double
    public var insulinDurationHours: Double = 6
    public var insulin: Insulin = .rapidActing
    /// Low threshold for oref's safety guards (mg/dL).
    public var threshold: Double = 70
    public var enableSMB = false
    public var enableUAM = false
    public var maxSMBBasalMinutes: Double = 30
    public var maxUAMSMBBasalMinutes: Double = 30
    public var smbDeliveryRatio: Double = 0.5
    public var bolusIncrement: Double = 0.05
    public var dynamicISF = false
    public var adjustmentFactor: Double = 0.8
    public var autosensMin: Double = 0.7
    public var autosensMax: Double = 1.2
    public var highTempTargetRaisesSensitivity = false
    public var lowTempTargetLowersSensitivity = false
    public var halfBasalExerciseTarget: Double = 160

    public init(maxBasal: Double, maxBolus: Double, maxIOB: Double) {
        self.maxBasal = maxBasal; self.maxBolus = maxBolus; self.maxIOB = maxIOB
    }
}

/// A temporary target (Trio "temp target"). With the sensitivity options on, a high target
/// makes oref treat you as more insulin-sensitive (Trio's exercise mode), a low one as less.
public struct OrefTempTarget: Equatable {
    public let start: Date
    public let durationMinutes: Double
    public let low: Double
    public let high: Double
    public init(start: Date, durationMinutes: Double, low: Double, high: Double) {
        self.start = start; self.durationMinutes = durationMinutes; self.low = low; self.high = high
    }
}

public struct OrefCurrentTemp: Equatable {
    public let rate: Double
    public let minutesRemaining: Int
    public let start: Date
    public init(rate: Double, minutesRemaining: Int, start: Date) {
        self.rate = rate; self.minutesRemaining = minutesRemaining; self.start = start
    }
}

public struct OrefInputs {
    public var now: Date
    /// At least 24 h for autosens; any order.
    public var glucose: [OrefGlucose]
    /// At least 24 h of temp basals, boluses, suspends and resumes; any order.
    public var doses: [OrefDose]
    public var carbs: [OrefCarb]
    public var basal: [OrefScheduleEntry]
    public var isf: [OrefScheduleEntry]
    public var carbRatio: [OrefScheduleEntry]
    public var targets: [OrefTargetEntry]
    public var settings: OrefSettings
    public var currentTemp: OrefCurrentTemp?
    public var reservoir: Double?
    /// Total daily dose: last 24 h, and average of recent days (for Dynamic ISF).
    public var tddLast24h: Double?
    public var tddAverage: Double?
    public var microBolusAllowed: Bool
    public var tempTarget: OrefTempTarget?

    public init(now: Date, glucose: [OrefGlucose], doses: [OrefDose], carbs: [OrefCarb], basal: [OrefScheduleEntry],
                isf: [OrefScheduleEntry], carbRatio: [OrefScheduleEntry], targets: [OrefTargetEntry], settings: OrefSettings,
                currentTemp: OrefCurrentTemp?, reservoir: Double?, tddLast24h: Double?, tddAverage: Double?, microBolusAllowed: Bool) {
        self.now = now; self.glucose = glucose; self.doses = doses; self.carbs = carbs; self.basal = basal; self.isf = isf
        self.carbRatio = carbRatio; self.targets = targets; self.settings = settings; self.currentTemp = currentTemp
        self.reservoir = reservoir; self.tddLast24h = tddLast24h; self.tddAverage = tddAverage; self.microBolusAllowed = microBolusAllowed
        self.tempTarget = nil
    }
}

// MARK: - Output

public struct OrefResult: Equatable {
    /// Temp basal to set (U/h) and for how long. nil rate = leave the current temp alone.
    public let rate: Double?
    public let durationMinutes: Double?
    /// Super micro bolus to deliver now (0 = none).
    public let smbUnits: Double
    public let reason: String
    public let eventualBG: Double?
    public let iob: Double?
    public let cob: Double?
    public let sensitivityRatio: Double?
    public let insulinReq: Double?
    /// Predicted glucose curves (5-minute steps from now): "iob", "zt", "cob", "uam".
    public let predictions: [String: [Int]]
    public let timestamp: Date

    public init(rate: Double?, durationMinutes: Double?, smbUnits: Double, reason: String, eventualBG: Double?, iob: Double?,
                cob: Double?, sensitivityRatio: Double?, insulinReq: Double?, predictions: [String: [Int]], timestamp: Date) {
        self.rate = rate; self.durationMinutes = durationMinutes; self.smbUnits = smbUnits; self.reason = reason
        self.eventualBG = eventualBG; self.iob = iob; self.cob = cob; self.sensitivityRatio = sensitivityRatio
        self.insulinReq = insulinReq; self.predictions = predictions; self.timestamp = timestamp
    }
}

public enum OrefEngineError: Error {
    case notEnoughGlucose
    case emptySchedule(String)
    case noDetermination
}

// MARK: - Engine

public enum OrefEngine {

    public static func determine(_ input: OrefInputs) throws -> OrefResult {
        guard input.glucose.count >= 3 else { throw OrefEngineError.notEnoughGlucose }
        guard !input.basal.isEmpty else { throw OrefEngineError.emptySchedule("basal") }
        guard !input.isf.isEmpty else { throw OrefEngineError.emptySchedule("isf") }
        guard !input.carbRatio.isEmpty else { throw OrefEngineError.emptySchedule("carb ratio") }
        guard !input.targets.isEmpty else { throw OrefEngineError.emptySchedule("targets") }

        let clock = input.now
        let s = input.settings

        // Settings
        var preferences = Preferences()
        preferences.maxIOB = dec(s.maxIOB)
        preferences.curve = s.insulin == .ultraRapid ? .ultraRapid : .rapidActing
        preferences.threshold_setting = dec(min(max(s.threshold, 60), 120))
        preferences.enableSMBAlways = s.enableSMB
        preferences.enableUAM = s.enableUAM
        preferences.maxSMBBasalMinutes = dec(s.maxSMBBasalMinutes)
        preferences.maxUAMSMBBasalMinutes = dec(s.maxUAMSMBBasalMinutes)
        preferences.smbDeliveryRatio = dec(s.smbDeliveryRatio)
        preferences.bolusIncrement = dec(s.bolusIncrement)
        preferences.useNewFormula = s.dynamicISF
        preferences.adjustmentFactor = dec(s.adjustmentFactor)
        preferences.autosensMin = dec(s.autosensMin)
        preferences.autosensMax = dec(s.autosensMax)
        preferences.highTemptargetRaisesSensitivity = s.highTempTargetRaisesSensitivity
        preferences.lowTemptargetLowersSensitivity = s.lowTempTargetLowersSensitivity
        preferences.exerciseMode = s.highTempTargetRaisesSensitivity
        preferences.halfBasalExerciseTarget = dec(s.halfBasalExerciseTarget)

        let pumpSettings = PumpSettings(insulinActionCurve: dec(s.insulinDurationHours), maxBolus: dec(s.maxBolus), maxBasal: dec(s.maxBasal))
        let basalProfile = sortedByStart(input.basal).map {
            BasalProfileEntry(start: clockString($0.startMinutes), minutes: $0.startMinutes, rate: dec($0.value))
        }
        let isf = InsulinSensitivities(units: .mgdL, userPreferredUnits: .mgdL, sensitivities: sortedByStart(input.isf).map {
            InsulinSensitivityEntry(sensitivity: dec($0.value), offset: $0.startMinutes, start: clockString($0.startMinutes))
        })
        let carbRatios = CarbRatios(units: .grams, schedule: sortedByStart(input.carbRatio).map {
            CarbRatioEntry(start: clockString($0.startMinutes), offset: $0.startMinutes, ratio: dec($0.value))
        })
        let bgTargets = BGTargets(units: .mgdL, userPreferredUnits: .mgdL, targets: input.targets.sorted { $0.startMinutes < $1.startMinutes }.map {
            BGTargetEntry(low: dec($0.low), high: dec($0.high), start: clockString($0.startMinutes), offset: $0.startMinutes)
        })

        var tempTargets: [TempTarget] = []
        if let t = input.tempTarget {
            tempTargets = [TempTarget(name: "Loop override", createdAt: t.start, targetTop: dec(t.high), targetBottom: dec(t.low),
                                      duration: dec(t.durationMinutes), enteredBy: "Loop", reason: "Loop override",
                                      isPreset: false, enabled: true, halfBasalTarget: dec(s.halfBasalExerciseTarget))]
        }

        let profile = try ProfileGenerator.generate(
            pumpSettings: pumpSettings, bgTargets: bgTargets, basalProfile: basalProfile, isf: isf,
            preferences: preferences, carbRatios: carbRatios, tempTargets: tempTargets, clock: clock)

        // History (newest first, as oref expects)
        let glucose = input.glucose.sorted { $0.date > $1.date }.map { g -> BloodGlucose in
            let mgdl = Int(g.mgdl.rounded())
            return BloodGlucose(sgv: mgdl, direction: nil, date: dec(g.date.timeIntervalSince1970 * 1000), dateString: g.date, glucose: mgdl)
        }
        let pumpHistory = pumpEvents(from: input.doses)
        let carbs = input.carbs.sorted { $0.date > $1.date }.map {
            CarbsEntry(id: UUID().uuidString, createdAt: $0.date, actualDate: $0.date, carbs: dec($0.grams), fat: nil, protein: nil,
                       note: nil, enteredBy: "Loop", isFPU: false, fpuID: nil)
        }

        // Autosens: 8 h and 24 h windows; use the lower ratio (more conservative), like Trio.
        var autosens = Autosens(ratio: 1, newisf: nil)
        if glucose.count >= 72 {
            let treatments = try IobHistory.calcTempTreatments(
                history: pumpHistory.map { $0.computedEvent() }, profile: profile, clock: clock, autosens: nil, zeroTempDuration: nil)
            let r8 = try AutosensGenerator.generate(glucose: glucose, pumpHistory: pumpHistory, basalProfile: basalProfile, profile: profile,
                                                    carbs: carbs, tempTargets: tempTargets, maxDeviations: 96, clock: clock, precomputedTreatments: treatments)
            let r24 = try AutosensGenerator.generate(glucose: glucose, pumpHistory: pumpHistory, basalProfile: basalProfile, profile: profile,
                                                     carbs: carbs, tempTargets: tempTargets, maxDeviations: 288, clock: clock, precomputedTreatments: treatments)
            autosens = r8.ratio < r24.ratio ? r8 : r24
        }

        let iob = try IobGenerator.generate(history: pumpHistory.removingDuplicateSuspendResumeEvents(), profile: profile,
                                            clock: clock, autosens: autosens)
        guard let meal = try MealGenerator.generate(pumpHistory: pumpHistory, profile: profile, basalProfile: basalProfile,
                                                    clock: clock, carbHistory: carbs, glucoseHistory: glucose) else {
            throw OrefEngineError.noDetermination
        }

        let scheduled = basalProfile.last { $0.minutes <= minutesFromMidnight(clock) }?.rate ?? basalProfile[0].rate
        let currentTemp: TempBasal
        if let t = input.currentTemp, t.minutesRemaining > 0 {
            currentTemp = TempBasal(duration: t.minutesRemaining, rate: dec(t.rate), temp: .absolute, timestamp: t.start)
        } else {
            currentTemp = TempBasal(duration: 0, rate: scheduled, temp: .absolute, timestamp: clock)
        }

        let tdd24 = dec(input.tddLast24h ?? 0), tddAvg = dec(input.tddAverage ?? input.tddLast24h ?? 0)
        let custom = TrioCustomOrefVariables(
            average_total_data: tddAvg, weightedAverage: tdd24 * 0.65 + tddAvg * 0.35, currentTDD: tdd24, past2hoursAverage: 0,
            date: clock, overridePercentage: 100, useOverride: false, duration: 0, unlimited: false, overrideTarget: 0,
            smbIsOff: !s.enableSMB, advancedSettings: false, isfAndCr: false, isf: false, cr: false, smbIsScheduledOff: false,
            start: 0, end: 0, smbMinutes: dec(s.maxSMBBasalMinutes), uamMinutes: dec(s.maxUAMSMBBasalMinutes))

        guard let d = try DeterminationGenerator.generate(
            profile: profile, preferences: preferences, currentTemp: currentTemp, iobData: iob, mealData: meal,
            autosensData: autosens, reservoirData: dec(input.reservoir ?? 100), glucose: glucose,
            microBolusAllowed: input.microBolusAllowed && s.enableSMB, trioCustomOrefVariables: custom, currentTime: clock) else {
            throw OrefEngineError.noDetermination
        }

        var predictions: [String: [Int]] = [:]
        if let p = d.predictions {
            if let v = p.iob { predictions["iob"] = v }
            if let v = p.zt { predictions["zt"] = v }
            if let v = p.cob { predictions["cob"] = v }
            if let v = p.uam { predictions["uam"] = v }
        }
        return OrefResult(
            rate: d.rate.map(dbl), durationMinutes: d.duration.map(dbl), smbUnits: d.units.map(dbl) ?? 0,
            reason: d.reason, eventualBG: d.eventualBG.map(Double.init), iob: d.iob.map(dbl), cob: d.cob.map(dbl),
            sensitivityRatio: d.sensitivityRatio.map(dbl), insulinReq: d.insulinReq.map(dbl), predictions: predictions,
            timestamp: clock)
    }

    // MARK: Helpers

    /// Loop doses → oref pump history, newest first. Temp basals become a TempBasalDuration + TempBasal pair.
    static func pumpEvents(from doses: [OrefDose]) -> [PumpHistoryEvent] {
        var events: [PumpHistoryEvent] = []
        for d in doses.sorted(by: { $0.start > $1.start }) {
            let id = UUID().uuidString
            switch d.kind {
            case .tempBasal:
                guard let rate = d.rate else { continue }
                let minutes = max(0, Int((d.end.timeIntervalSince(d.start) / 60).rounded()))
                events.append(PumpHistoryEvent(id: id + "-d", type: .tempBasalDuration, timestamp: d.start, durationMin: minutes))
                events.append(PumpHistoryEvent(id: id, type: .tempBasal, timestamp: d.start, rate: dec(rate), temp: .absolute))
            case .bolus:
                guard let units = d.units, units > 0 else { continue }
                events.append(PumpHistoryEvent(id: id, type: .bolus, timestamp: d.start, amount: dec(units), duration: 0, isSMB: d.automatic))
            case .suspend:
                events.append(PumpHistoryEvent(id: id, type: .pumpSuspend, timestamp: d.start))
            case .resume:
                events.append(PumpHistoryEvent(id: id, type: .pumpResume, timestamp: d.start))
            }
        }
        return events
    }

    static func dec(_ x: Double) -> Decimal { Decimal(string: String(format: "%.4f", x)) ?? Decimal(x) }
    static func dbl(_ x: Decimal) -> Double { NSDecimalNumber(decimal: x).doubleValue }

    static func clockString(_ minutes: Int) -> String {
        String(format: "%02d:%02d:00", minutes / 60, minutes % 60)
    }

    static func minutesFromMidnight(_ date: Date) -> Int {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    static func sortedByStart(_ entries: [OrefScheduleEntry]) -> [OrefScheduleEntry] {
        var sorted = entries.sorted { $0.startMinutes < $1.startMinutes }
        // oref requires the first entry at midnight.
        if let first = sorted.first, first.startMinutes != 0 {
            sorted.insert(OrefScheduleEntry(startMinutes: 0, value: sorted.last!.value), at: 0)
        }
        return sorted
    }
}
