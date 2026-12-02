import { CLAY_ACTION } from './AccessibleColors';
@Component
export struct BottomBar {
  @Prop tab: string = '首页'
  @Prop reduceMotion: boolean = false
  onTab: (label: string) => void = () => {}
  onAdd: () => void = () => {}
  @State private pressed: boolean = false

  @Builder
  private tabItem(label: string, icon: Resource) {
    Column({ space: 1 }) {
      Stack() {
        Image(icon).width(22).height(22).objectFit(ImageFit.Contain)
      }.width(44).height(28).borderRadius(14)
        .backgroundColor(this.tab === label ? '#F2DABC' : Color.Transparent)
      Text(label).fontSize(12).fontColor(this.tab === label ? '#834D32' : '#7D6657')
        .fontWeight(this.tab === label ? FontWeight.Bold : FontWeight.Regular)
    }.layoutWeight(1).height(54).justifyContent(FlexAlign.Center)
      .onClick(() => this.onTab(label))
      .accessibilityGroup(true).accessibilityText(label)
  }

  build() {
    Row() {
      this.tabItem('首页', $r('app.media.nav_home'))
      this.tabItem('账单', $r('app.media.nav_bills'))
      Stack() {
        Circle().width(58).height(58).fill('#F3DCC0')
          .scale({ x: this.pressed ? 1.09 : 1, y: this.pressed ? 1.09 : 1 })
          .animation({ duration: this.reduceMotion ? 0 : 160, curve: Curve.EaseOut })
        Button({ type: ButtonType.Circle }) {
          Image($r('app.media.nav_add')).width(34).height(34)
            .rotate({ angle: this.pressed ? 13 : 0 })
            .animation({ duration: this.reduceMotion ? 0 : 180, curve: Curve.EaseOut })
        }.width(50).height(50).backgroundColor(CLAY_ACTION).padding(0)
          .scale({ x: this.pressed ? 0.94 : 1, y: this.pressed ? 0.94 : 1 })
          .animation({ duration: this.reduceMotion ? 0 : 160, curve: Curve.EaseOut })
          .shadow({ radius: 4, color: '#336B4935', offsetY: 2 })
          .id('addBill').accessibilityText('记一笔')
          .onTouch((event: TouchEvent) => {
            if (event.type === TouchType.Down) {
              this.pressed = !this.reduceMotion
            } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
              this.pressed = false
            }
          }).onClick(() => this.onAdd())
      }.width(64).height(62).translate({ y: -2 })
      this.tabItem('洞察', $r('app.media.nav_stats'))
      this.tabItem('我的', $r('app.media.nav_profile'))
    }.width('100%').height(64).padding({ left: 8, right: 8 })
      .backgroundColor('#FFFAEE').border({ width: { top: 0.7 }, color: '#E3D3BC' })
  }
}
