@Entry
@Component
struct Index {
  build() {
    Column() {
      Text('emkit unit tests running…')
        .fontSize(18)
        .fontColor('#999')
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
  }
}
