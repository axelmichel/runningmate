// Shows what App Store Connect has for the companion app: builds, their processing state, TestFlight groups.
// Prints no secrets and no personal data (no tester names or emails).
import { sign } from 'node:crypto'

const { ASC_KEY_P8: key, ASC_KEY_ID: kid, ASC_ISSUER_ID: iss } = process.env
const b64 = o => Buffer.from(JSON.stringify(o)).toString('base64url')
const now = Math.floor(Date.now() / 1000)
const unsigned = `${b64({ alg: 'ES256', kid, typ: 'JWT' })}.${b64({ iss, iat: now, exp: now + 600, aud: 'appstoreconnect-v1' })}`
const jwt = `${unsigned}.${sign('sha256', Buffer.from(unsigned), { key, dsaEncoding: 'ieee-p1363' }).toString('base64url')}`
const get = async path => {
  const r = await fetch(`https://api.appstoreconnect.apple.com${path}`, { headers: { Authorization: `Bearer ${jwt}` } })
  const body = await r.json()
  if (!r.ok) throw new Error(`${path}: ${r.status} ${JSON.stringify(body.errors?.map(e => e.detail))}`)
  return body
}

const [app] = (await get('/v1/apps?filter[bundleId]=com.axelmichel.runningmate.companion')).data
if (!app) throw new Error('No app with this bundle ID in App Store Connect')
console.log(`App: ${app.attributes.name}`)
const builds = await get(`/v1/builds?filter[app]=${app.id}&sort=-uploadedDate&limit=5&include=buildBetaDetail,betaGroups`)
for (const b of builds.data) {
  const beta = builds.included?.find(i => i.type === 'buildBetaDetails' && i.id === b.relationships.buildBetaDetail.data?.id)
  const groups = (b.relationships.betaGroups?.data ?? []).map(g => builds.included?.find(i => i.id === g.id)?.attributes.name)
  console.log(`Build ${b.attributes.version}: processing=${b.attributes.processingState}, uploaded=${b.attributes.uploadedDate}, ` +
    `internal=${beta?.attributes.internalBuildState}, encryption-declared=${b.attributes.usesNonExemptEncryption}, groups=[${groups.join(', ')}]`)
}
if (!builds.data.length) console.log('No builds')
for (const g of (await get(`/v1/apps/${app.id}/betaGroups?limit=50`)).data) {
  const testers = (await get(`/v1/betaGroups/${g.id}/betaTesters?limit=50`)).data
  console.log(`Group "${g.attributes.name}": internal=${g.attributes.isInternalGroup}, all-builds=${g.attributes.hasAccessToAllBuilds}, ` +
    `testers=${testers.length} (invite states: ${testers.map(t => t.attributes.state).join(', ') || 'none'})`)
}
