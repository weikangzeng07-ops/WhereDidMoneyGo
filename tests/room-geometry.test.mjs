import assert from 'node:assert/strict'
import { test } from 'node:test'
import { stripTypeScriptTypes } from 'node:module'
import { readFileSync } from 'node:fs'

const project = new URL('../entry/src/main/', import.meta.url)
const layout = JSON.parse(readFileSync(new URL('resources/rawfile/room_layout.json', project),'utf8'))
const code = readFileSync(new URL('ets/components/RoomGeometry.ets', project),'utf8')
const { fitImage, normalized, onImage, hitRegion, arrangeLabels } =
  new Function(stripTypeScriptTypes(code.replace(/^export /gm,'')) +
    '\nreturn {fitImage,normalized,onImage,hitRegion,arrangeLabels}')()
const regions = layout.regions
// Independent landmarks measured from a 1024 × 768 preview of the final artwork.
const landmarks = [
  ['food',272,392], ['drink',76,437], ['study',129,257], ['digital',394,216],
  ['clothing',618,212], ['daily',759,241], ['transport',895,320],
  ['entertainment',509,540], ['entertainment',728,381], ['sports',151,601],
  ['other',865,548], ['',491,383], ['',550,42]
]
test('scene schema and ten furniture hotspots',()=>{
  assert.equal(new Set(regions.map(r=>r.categoryId)).size,10)
  assert.equal(regions.length,10)
  for(const r of regions){
    assert.equal(hitRegion(regions,r.focusAnchor),r.categoryId)
    assert.equal(hitRegion(regions,r.animationTarget),r.categoryId)
    for(const contour of [r.polygon,...r.additionalPolygons]) {
      assert.ok(contour.length >= 3)
      for(const p of contour) assert.ok(p.x >= 0 && p.x <= 1 && p.y >= 0 && p.y <= 1)
    }
  }
  for(const [id,x,y] of landmarks) assert.equal(hitRegion(regions,{x:x/1024,y:y/768}),id)
})
test('letterbox, normalized transforms, blank space, overlap priority',()=>{
  for(const [w,h] of [[340,255],[240,300],[673,230],[500,500]]) {
    const frame=fitImage(w,h,layout.imageWidth,layout.imageHeight)
    for(const [id,x,y] of landmarks) {
      const point={x:x/1024,y:y/768}
      const result=normalized(onImage(point,frame),frame)
      assert.ok(Math.abs(result.x-point.x)<1e-9 && Math.abs(result.y-point.y)<1e-9)
      assert.equal(hitRegion(regions,result),id)
    }
    if(frame.y>0) assert.equal(hitRegion(regions,normalized({x:w/2,y:frame.y/2},frame)),'')
    if(frame.x>0) assert.equal(hitRegion(regions,normalized({x:frame.x/2,y:h/2},frame)),'')
  }
  const low=regions[0]
  const high={...low,categoryId:'test',zIndex:low.zIndex+1}
  assert.equal(hitRegion([high,low],low.focusAnchor),'test')
  assert.equal(hitRegion([low,high],low.polygon[0]),'test')
})
test('all labels remain inside picture and do not intersect across viewport sizes',()=>{
  for (const w of [220,240,285,320,340,360,390,480,720,1024]) {
    const frame=fitImage(w,w*.75,layout.imageWidth,layout.imageHeight)
    const boxes=arrangeLabels(regions,frame,Math.min(80,Math.max(47,w*.149)),w>=430?33:27)
    for(let i=0;i<boxes.length;i++) {
      const a=boxes[i]
      assert.ok(a.x>=0 && a.y>=0 && a.x+a.w<=frame.w+.01 && a.y+a.h<=frame.h+.01)
      for(const b of boxes.slice(i+1)) assert.ok(a.x+a.w<=b.x || b.x+b.w<=a.x ||
        a.y+a.h<=b.y || b.y+b.h<=a.y,'Collision at '+w+'vp')
    }
  }
})
