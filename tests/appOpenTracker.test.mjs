import test from 'node:test'
import assert from 'node:assert/strict'
import { trackAppOpens } from '../src/services/appOpenTracker.js'
test('records initial open and background return, coalesces overlapping lifecycle events and cleans up', async () => {
 const doc=new EventTarget(), win=new EventTarget()
 doc.visibilityState='visible'
 let count=0, time=0
 const stop=trackAppOpens({documentTarget:doc,windowTarget:win,record:()=>{count++},now:()=>time})
 win.dispatchEvent(new Event('focus')); win.dispatchEvent(new Event('pageshow'))
 await Promise.resolve(); assert.equal(count,1)
 doc.visibilityState='hidden';doc.dispatchEvent(new Event('visibilitychange'))
 time=100;doc.visibilityState='visible';doc.dispatchEvent(new Event('visibilitychange'))
 win.dispatchEvent(new Event('focus'))
 await Promise.resolve(); assert.equal(count,2)
 time=5000;win.dispatchEvent(new Event('pageshow'))
 await Promise.resolve();assert.equal(count,3)
 stop();time=10000;win.dispatchEvent(new Event('focus'))
 await Promise.resolve();assert.equal(count,3)
})
test('hidden load is not access; failed writes are retried on the next open', async () => {
 const doc=new EventTarget(),win=new EventTarget();doc.visibilityState='hidden'
 let count=0
 const stop=trackAppOpens({documentTarget:doc,windowTarget:win,record:()=>{count++;if(count===1)throw new Error('offline')}})
 await Promise.resolve();assert.equal(count,0)
 doc.visibilityState='visible';doc.dispatchEvent(new Event('visibilitychange'))
 await new Promise(resolve=>setTimeout(resolve,0));assert.equal(count,1)
 win.dispatchEvent(new Event('online'))
 await Promise.resolve();assert.equal(count,2)
 stop()
})
