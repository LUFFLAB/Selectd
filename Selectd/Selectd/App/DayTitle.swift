import Foundation

/// 올해가 아니면 요일 대신 연도를 보여 준다.
func dayTitle(_ day: Date) -> String {
    Calendar.current.isDate(day, equalTo: .now, toGranularity: .year)
        ? day.formatted(.dateTime.month(.wide).day().weekday(.abbreviated))
        : day.formatted(.dateTime.year().month(.abbreviated).day())
}

func yearsAgo(_ years: Int) -> String {
    String(format: String(localized: "feed.yearsAgo"), years)
}
