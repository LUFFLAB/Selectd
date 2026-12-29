import Foundation
import Testing
@testable import PhotoCleaner

@Suite("장소, 연도, 닮은 사진 묶기")
struct PlaceTests {
    private let seongsu = Spot(latitude: 37.5446, longitude: 127.0559)
    private let yeonnam = Spot(latitude: 37.5620, longitude: 126.9250)
    private let jeju = Spot(latitude: 33.4996, longitude: 126.5312)

    private func shots(_ prefix: String, _ spot: Spot?, _ start: Date, days: Int, each: Int) -> [Shot] {
        (0..<days).flatMap { day in
            (0..<each).map { Shot(id: "\(prefix)\(day)-\($0)", date: start.addingTimeInterval(Double(day) * 86_400 + Double($0) * 600), spot: spot) }
        }
    }

    @Test("생활권을 벗어나 찍은 며칠을 한 묶음으로 만들고, 집 근처 사진은 넣지 않는다")
    func trips() {
        let home = shots("home", seongsu, date(2026, 3, 1), days: 6, each: 3)
        let trip = shots("jeju", jeju, date(2026, 5, 3), days: 4, each: 5)
        let index = RollIndex(home + trip + shots("later", yeonnam, date(2026, 5, 7), days: 1, each: 3), calendar: seoul)
        #expect(index.trips.count == 1)
        #expect(index.trips[0].shots.count == 20)
        #expect(index.trips[0].spot.meters(to: jeju) < 1_000)
        #expect(index.rolls[index.trips[0].id]?.shots.count == 20)
        #expect(index.places.map(\.shots.count) == [18])
    }

    @Test("사는 곳을 알 만큼 사진이 없으면 여행을 짐작하지 않는다")
    func unknownHome() {
        let index = RollIndex(shots("a", seongsu, date(2026, 3, 1), days: 2, each: 4) + shots("b", jeju, date(2026, 5, 3), days: 2, each: 9), calendar: seoul)
        #expect(index.trips.isEmpty)
    }

    @Test("이사한 뒤에는 새로 사는 곳을 여행으로 보지 않는다")
    func moved() {
        let index = RollIndex(shots("old", seongsu, date(2025, 3, 1), days: 20, each: 2) + shots("new", jeju, date(2026, 3, 1), days: 9, each: 2), calendar: seoul)
        #expect(index.trips.isEmpty)
    }

    @Test("위치가 없는 사진은 장소 묶음에 끼워 넣지 않는다")
    func unlocated() {
        let home = shots("home", seongsu, date(2026, 3, 1), days: 5, each: 3)
        let trip = shots("jeju", jeju, date(2026, 5, 3), days: 2, each: 5) + shots("saved", nil, date(2026, 5, 3), days: 2, each: 5)
        let index = RollIndex(home + trip, calendar: seoul)
        #expect(index.trips[0].shots.allSatisfy { $0.id.hasPrefix("jeju") })
    }

    @Test("지난해까지만 연도로 묶고 스크린샷은 뺀다")
    func years() {
        let index = RollIndex([Shot(id: "a", date: date(2024, 5, 1)), Shot(id: "b", date: date(2025, 5, 1)),
                               Shot(id: "c", date: date(2026, 5, 1)), Shot(id: "d", date: date(2023, 5, 1), kind: .screenshot)],
                              today: date(2026, 12, 23), calendar: seoul)
        #expect(index.years == [2025, 2024])
        #expect(index.rolls[RollIndex.yearID(2024)]?.shots.map(\.id) == ["a"])
    }

    @Test("용량을 아는 큰 동영상만 큰 것부터 놓는다")
    func large() {
        let clips = (0..<4).map { shot("v\($0)", Double($0), .video) }
        let index = RollIndex(clips, sizes: ["v0": 60_000_000, "v1": 900_000_000, "v2": 1_000], calendar: seoul)
        #expect(index.rolls[Roll.largeID]?.shots.map(\.id) == ["v1", "v0"])
    }

    @Test("주소에서 번지를 빼고 동네 이름만 쓴다")
    func areas() {
        #expect(PlaceNames.area(in: "서울특별시 성동구 성수동2가 300-1", language: "ko") == "성동구 성수동2가")
        #expect(PlaceNames.area(in: "제주시 이도이동 1034-2", language: "ko") == "제주시 이도이동")
        #expect(PlaceNames.area(in: "25 Rue Quincampoix, Paris", language: "en") == "Rue Quincampoix")
        #expect(PlaceNames.area(in: "서울특별시 성동구 왕십리로 83-21", language: "ko") == "서울 성동구")
        #expect(PlaceNames.area(in: "지공로 12", language: "ko") == nil)
        #expect(PlaceNames.area(in: "75-5", language: "ko") == nil)
        #expect(PlaceNames.area(in: "世田谷区北沢2丁目12-11", language: "ja") == "世田谷区北沢")
        #expect(PlaceNames.area(in: "千代田区丸の内2丁目4", language: "ja") == "千代田区丸の内")
        #expect(PlaceNames.area(in: "大安區信義路四段12號", language: "zh") == "大安區信義路四段")
        #expect(PlaceNames.area(in: "三重區重陽路二段7之2號", language: "zh") == "三重區重陽路二段")
        #expect(PlaceNames.area(in: "上海长乐路", language: "zh") == "上海长乐路")
    }

    @Test("하루의 지역은 가장 많이 찍은 동네이고, 위치가 없으면 비워 둔다")
    func neighborhood() throws {
        let start = date(2026, 3, 1)
        let mixed = shots("a", seongsu, start, days: 1, each: 5) + shots("b", yeonnam, start, days: 1, each: 2) + shots("c", nil, start, days: 1, each: 9)
        #expect(try #require(Outing.neighborhood(of: mixed)).meters(to: seongsu) < 100)
        #expect(Outing.neighborhood(of: shots("c", nil, start, days: 1, each: 3)) == nil)
    }

    @Test("조금씩 움직이며 찍은 열 장은 두 장씩 쪼개지지 않고 한 묶음이 된다")
    func driftingScene() {
        // 바로 옆 사진끼리만 닮고, 첫 사진과 마지막 사진은 많이 다르다.
        let dates = (0..<10).map { noon.addingTimeInterval(Double($0) * 40) }
        #expect(Likeness.groups(dates) { abs($0 - $1) == 1 } == [Array(0..<10)])
    }

    @Test("다른 장면이 끼어 있어도 닮은 사진끼리 묶고, 시간이 멀거나 홀로 남은 사진은 넣지 않는다")
    func mixedScenes() {
        let scenes = [1, 2, 1, 2, 1, 3, 1]
        let dates = [0, 5, 10, 15, 20, 25, 5_000].map { noon.addingTimeInterval($0) }
        #expect(Likeness.groups(dates) { scenes[$0] == scenes[$1] } == [[0, 2, 4], [1, 3]])
    }

    @Test("앞뒤로 가까이 찍은 사진만 견주고 동영상은 뺀다")
    func candidates() {
        #expect(PhotoSurvey.close([shot("a", 0), shot("b", 20), shot("clip", 21, .video), shot("c", 2_000)]).map(\.id) == ["a", "b"])
    }

    @Test("여행이 여럿이어도 서로 덮어쓰지 않는다")
    func sameDayTrips() {
        let home = shots("home", seongsu, date(2026, 3, 1), days: 6, each: 3)
        let index = RollIndex(home + shots("jeju", jeju, date(2026, 5, 3), days: 2, each: 5) + shots("again", jeju, date(2026, 6, 3), days: 2, each: 5), calendar: seoul)
        #expect(Set(index.trips.map(\.id)).count == 2)
        #expect(index.trips.allSatisfy { index.rolls[$0.id]?.shots == $0.shots })
    }
}
