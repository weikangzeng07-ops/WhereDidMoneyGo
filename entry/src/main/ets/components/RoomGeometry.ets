export interface Point { x: number; y: number }
export interface Box { x: number; y: number; w: number; h: number }
export interface Region {
  categoryId: string
  name: string
  zIndex: number
  highlightColor: string
  labelAnchor: Point
  focusAnchor: Point
  animationTarget: Point
  polygon: Point[]
  additionalPolygons: Point[][]
}
export interface FloorPlan { imageWidth: number; imageHeight: number; regions: Region[] }

export function fitImage(w: number, h: number, imageWidth: number, imageHeight: number): Box {
  const scale = Math.min(w / imageWidth, h / imageHeight)
  const fittedW = scale * imageWidth
  const fittedH = scale * imageHeight
  return { x: (w - fittedW) / 2, y: (h - fittedH) / 2, w: fittedW, h: fittedH }
}

export function onImage(p: Point, area: Box): Point {
  return { x: area.x + p.x * area.w, y: area.y + p.y * area.h }
}

export function normalized(p: Point, area: Box): Point {
  return { x: (p.x - area.x) / area.w, y: (p.y - area.y) / area.h }
}

// Boundary-inclusive even/odd crossing, evaluated in image coordinates.
export function contains(p: Point, vertices: Point[]): boolean {
  let inside = false
  for (let i = 0, j = vertices.length - 1; i < vertices.length; j = i++) {
    const a = vertices[j]
    const b = vertices[i]
    const cross = (p.x - a.x) * (b.y - a.y) - (p.y - a.y) * (b.x - a.x)
    if (Math.abs(cross) < 1e-9 && p.x >= Math.min(a.x,b.x) && p.x <= Math.max(a.x,b.x) &&
        p.y >= Math.min(a.y,b.y) && p.y <= Math.max(a.y,b.y)) return true
    if ((a.y > p.y) !== (b.y > p.y) && p.x < a.x + (p.y - a.y) * (b.x - a.x) / (b.y - a.y)) {
      inside = !inside
    }
  }
  return inside
}

export function hitRegion(regions: Region[], p: Point): string {
  if (p.x < 0 || p.x > 1 || p.y < 0 || p.y > 1) return ''
  let id = ''
  let highest = -Infinity
  for (const region of regions) {
    if (region.zIndex >= highest && (contains(p, region.polygon) ||
        region.additionalPolygons.some((poly: Point[]) => contains(p, poly)))) {
      id = region.categoryId
      highest = region.zIndex
    }
  }
  return id
}

function overlap(a: Box, b: Box): number {
  return Math.max(0, Math.min(a.x + a.w, b.x + b.w) - Math.max(a.x,b.x)) *
    Math.max(0, Math.min(a.y + a.h, b.y + b.h) - Math.max(a.y,b.y))
}

// Choose the closest free position to the artwork anchor. Search outward in
// normalized layout order, with a gap around each previously reserved label.
export function arrangeLabels(regions: Region[], area: Box, width: number, height: number): Box[] {
  const result: Box[] = []
  for (const region of regions) {
    const anchor = onImage(region.labelAnchor, area)
    const originX = anchor.x - width / 2
    const originY = anchor.y - height / 2
    let best: Box = { x: area.x, y: area.y, w: width, h: height }
    let score = Infinity
    for (let ring = 0; ring < 19; ring++) {
      const samples = ring === 0 ? 1 : 16
      for (let i = 0; i < samples; i++) {
        const angle = i * 2 * Math.PI / samples
        const x = Math.max(area.x, Math.min(area.x + area.w - width, originX + Math.cos(angle) * ring * 6))
        const y = Math.max(area.y, Math.min(area.y + area.h - height, originY + Math.sin(angle) * ring * 6))
        const padded: Box = { x: x - 2, y: y - 2, w: width + 4, h: height + 4 }
        let occupied = 0
        for (const placed of result) occupied += overlap(padded, placed)
        const cost = occupied * 100000 + (x - originX) * (x - originX) + (y - originY) * (y - originY)
        if (cost < score) { score = cost; best = { x: x, y: y, w: width, h: height } }
      }
      if (score <= Math.pow(ring * 6, 2) + 0.01) break
    }
    result.push(best)
  }
  return result
}
