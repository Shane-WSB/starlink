import Foundation

@main enum OrbitChecks {
    static func main() {
        // A public CelesTrak element set and an SGP4 reference at a synthetic observer.
        let csv = """
            OBJECT_NAME,OBJECT_ID,EPOCH,MEAN_MOTION,ECCENTRICITY,INCLINATION,RA_OF_ASC_NODE,ARG_OF_PERICENTER,MEAN_ANOMALY,EPHEMERIS_TYPE,CLASSIFICATION_TYPE,NORAD_CAT_ID,ELEMENT_SET_NO,REV_AT_EPOCH,BSTAR,MEAN_MOTION_DOT,MEAN_MOTION_DDOT
            STARLINK-4781,2022-114AV,2026-12-31T20:00:01.999008,15.66494888,.0001184,53.1601,352.8923,100.5679,210.7652,0,U,53861,999,595,.16346E-2,.176844E-2,0
            """
        let catalog = OrbitCatalog(Data(csv.utf8))!
        let site = Observer("36,-90")!
        let t = Date(timeIntervalSince1970: 1798765204.427768)
        let passes = catalog.passes(over: site, at: t)
        precondition(passes.count == 1 && passes[0].id == "4781")
        let p = passes[0]
        let rad = Double.pi / 180
        let error =
            acos(
                sin(p.elevation * rad) * sin(77.4095 * rad) + cos(p.elevation * rad) * cos(77.4095 * rad)
                    * cos((p.azimuth - 268.7706) * rad)) / rad
        precondition(error < 1.5)
        precondition(catalog.passes(over: site, at: t.addingTimeInterval(86400 * 3)).isEmpty)
        precondition(Observer("91,0") == nil && Observer("nan,0") == nil)
        precondition(OrbitCatalog(Data("error".utf8)) == nil)
        print("Projection, stale orbit and invalid input checks passed.")
    }
}
