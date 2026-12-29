import QtQuick
import qs.Commons
import qs.Commons as Commons

// The fill of one kind of token: always the theme's main colour, told apart by texture, so it works in every
// theme, one-coloured ones too, and without telling colours apart. The kind with most area is the solid one.
Canvas {
  id: root

  // 0 new input: dots. 1 output: crossed lines. 2 re-read: solid. 3 cache write: stripes.
  required property int kind
  property color ink: Commons.Color.accent

  onInkChanged: requestPaint()
  onKindChanged: requestPaint()
  onWidthChanged: requestPaint()
  onHeightChanged: requestPaint()

  onPaint: {
    var ctx = getContext("2d")
    ctx.reset()
    if (width <= 0 || height <= 0) return
    // Too thin for a texture to repeat: a plain tint, one per kind so thin neighbours stay apart.
    var plain = root.kind === 2 || width < Style.space(6)
    ctx.fillStyle = root.kind === 2 ? root.ink : Util.alpha(root.ink, (plain ? [0.3, 0.6, 1, 0.45] : [0.1, 0.18, 1, 0.3])[root.kind])
    ctx.fillRect(0, 0, width, height)
    if (plain) return
    ctx.fillStyle = root.ink
    ctx.strokeStyle = root.ink
    ctx.beginPath()
    if (root.kind === 0) {
      var gap = Style.space(5), r = Style.space(1.3)
      for (var row = 0, y = gap / 2; y < height + r; y += gap / 2 * 1.2, row++)
        for (var x = row % 2 ? gap : gap / 2; x < width + r; x += gap) { ctx.moveTo(x + r, y); ctx.arc(x, y, r, 0, 2 * Math.PI) }
      ctx.fill()
      return
    }
    var step = root.kind === 1 ? Style.space(5) : Style.space(6)
    ctx.lineWidth = root.kind === 1 ? Style.space(1) : Style.space(2.6)
    for (var s = -height; s < width + height; s += step) {
      ctx.moveTo(s, height); ctx.lineTo(s + height, 0)
      if (root.kind === 1) { ctx.moveTo(s, 0); ctx.lineTo(s + height, height) }
    }
    ctx.stroke()
  }
}
