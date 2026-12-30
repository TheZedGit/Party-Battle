import test from 'node:test'
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'

const file = path => readFileSync(new URL('../'+path,import.meta.url))
function png(path, size, alpha = false) {
  const b=file(path)
  assert.equal(b.subarray(1,4).toString(),'PNG')
  assert.equal(b.readUInt32BE(16),size,path)
  assert.equal(b.readUInt32BE(20),size,path)
  assert.equal(b[25],alpha ? 6 : 2,path)
  assert.ok(b.length>size*2,path)
}

test('the iOS icon catalog is complete, opaque and paired with the launch mark',()=>{
  const base='ios/Runner/Assets.xcassets/'
  const dir=base+'AppIcon.appiconset/'
  for(const entry of JSON.parse(file(dir+'Contents.json')).images){
    png(dir+entry.filename,Number(entry.size.split('x')[0])*parseInt(entry.scale))
  }
  for(const n of [1,2,3]) png(base+'LaunchImage.imageset/LaunchImage'+(n===1?'':'@'+n+'x')+'.png',160*n,true)
  assert.match(file('ios/Runner/Base.lproj/LaunchScreen.storyboard').toString(),/width="160" height="160"/)
})
test('Android launcher, adaptive foreground and launch themes use the new mark',()=>{
  const root='android/app/src/main/res/'
  for(const [density,size] of Object.entries({mdpi:48,hdpi:72,xhdpi:96,xxhdpi:144,xxxhdpi:192})){
    png(root+'mipmap-'+density+'/ic_launcher.png',size,true)
    png(root+'drawable-'+density+'/party_mark.png',size*108/48,true)
  }
  assert.match(file(root+'mipmap-anydpi-v26/ic_launcher.xml').toString(),/@drawable\/party_mark/)
  for(const v of ['drawable','drawable-v21'])assert.match(file(root+v+'/launch_background.xml').toString(),/party_mark/)
  for(const v of ['values-v31','values-night-v31'])assert.match(file(root+v+'/styles.xml').toString(),/windowSplashScreenAnimatedIcon/)
})
test('web launch icons have standard and mask-safe variants',()=>{
  for(const n of [192,512]){
    png('web/icons/Icon-'+n+'.png',n)
    png('web/icons/Icon-maskable-'+n+'.png',n)
    assert.notDeepEqual(file('web/icons/Icon-'+n+'.png'),file('web/icons/Icon-maskable-'+n+'.png'))
  }
  png('web/favicon.png',48)
})
