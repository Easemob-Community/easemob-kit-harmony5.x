@Entry
@Component
struct Index {
  build() {
    Column() {
      Text('EmKit Test Runner')
        .fontSize(24)
        .fontWeight(FontWeight.Bold)
      Text('Running tests...')
        .fontSize(16)
        .margin({ top: 8 })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
  }
}
