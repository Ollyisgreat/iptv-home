' ===================================================================
'  Jelly TV: channels made from the Jellyfin library, running on a fixed
'  schedule like real TV (you join part-way through, with Now / Next).
'  The whole library stays in this thread; screens only ask small questions.
' ===================================================================
sub init()
  m.top.functionName = "work"
end sub

sub work()
  port = CreateObject("roMessagePort")
  m.top.observeField("req", port)
  m.lib = invalid
  m.ch = []
  m.builtFor = ""
  m.EPOCH = 1767225600   ' 1 Jan 2026 UTC
  while true
    msg = wait(0, port)
    if type(msg) = "roSGNodeEvent" then
      q = msg.getData()
      if q <> invalid then
        out = invalid
        m.where = ""
        try
          out = handle(q)
        catch err
          out = {ok: false, err: toStr(err.message) + " (" + toStr(m.where) + ")"}
        end try
        if out = invalid then out = {ok: false}
        out.tag = toStr(q.tag)
        out.op = toStr(q.op)
        out.seq = q.seq
        m.top.resp = out
      end if
    end if
  end while
end sub

function handle(q as object) as object
  op = toStr(q.op)
  if op = "load" then return ensure(isTrue(q.force))
  r = ensure(false)
  if not r.ok then return r
  m.where = op
  if op = "list" then return {ok: true, ch: listAll()}
  if op = "slots" then return {ok: true, i: q.i, slots: slotList(Int(num(q.i)), 4)}
  if op = "tune" then return tune(Int(num(q.i)))
  if op = "next" then return advance(Int(num(q.i)), Int(num(q.idx)))
  if op = "grid" then return grid(Int(num(q.ws)), Int(num(q.span)))
  if op = "from" then return play(Int(num(q.i)), Int(num(q.idx)), 0)
  return {ok: false}
end function

' ---------- the library: from the cache file, or two big Jellyfin calls ----------
function ensure(force as boolean) as object
  m.where = "account"
  a = jtAcct()
  if a.token = "" or a.server = "" or a.uid = "" then return {ok: false, err: "Connect Jellyfin in Settings"}
  key = a.server + "|" + a.uid
  fresh = m.lib <> invalid and m.builtFor = key and nowSec() - m.lib.t < 43200
  if fresh and not force then return {ok: true, n: m.ch.count()}
  path = "cachefs:/jtv_" + enc(a.uid) + ".json"
  L = invalid
  m.where = "cache"
  if not force then
    txt = ReadAsciiFile(path)
    if txt <> "" then
      c = ParseJson(txt)
      if c <> invalid then
        if Int(num(c.v)) = 2 and toStr(c.key) = key and nowSec() - Int(num(c.t)) < 43200 then L = c
      end if
    end if
  end if
  if L = invalid then
    m.where = "download"
    L = fetchLib(a)
    if L = invalid then return {ok: false, err: "Jellyfin: " + toStr(m.netErr) + " (" + toStr(m.where) + ")"}
    L.key = key
    WriteAsciiFile(path, FormatJson(L))
  end if
  m.lib = L
  m.builtFor = key
  m.where = "channels"
  m.ch = buildChannels(L)
  m.where = "schedule"
  return {ok: true, n: m.ch.count()}
end function

' the account, read defensively (this runs on its own thread)
function jtAcct() as object
  g = m.global
  if g <> invalid then
    a = g.alt
    if type(a) = "roAssociativeArray" then
      if toStr(a.token) <> "" then return {server: toStr(a.server), token: toStr(a.token), uid: toStr(a.uid)}
    end if
    c = g.cfg
    if type(c) = "roAssociativeArray" then return {server: toStr(c.jfServer), token: toStr(c.jfToken), uid: toStr(c.jfUid)}
  end if
  return {server: "", token: "", uid: ""}
end function

function fetchLib(a as object) as dynamic
  m.netErr = ""
  b = a.server + "/Items?userId=" + a.uid + "&Recursive=true&EnableImages=false&ImageTypeLimit=0&EnableUserData=false&EnableTotalRecordCount=false&IsMissing=false"
  out = {titles: [], eps: {}}
  if not pages(b + "&IncludeItemTypes=Movie,Series&Fields=Genres,Studios&SortBy=SortName", a.token, 1000, "t", out) then return invalid
  if not pages(b + "&IncludeItemTypes=Episode&Fields=PremiereDate,ProductionYear&SortBy=SeriesSortName,ParentIndexNumber,IndexNumber", a.token, 1500, "e", out) then return invalid
  return {v: 2, t: nowSec(), titles: out.titles, eps: out.eps}
end function

sub addTitle(x as object, out as object)
  g = ""
  for each s in toArr(x.Genres)
    g = g + "|" + LCase(toStr(s))
  end for
  st = ""
  for each s in toArr(x.Studios)
    st = st + "|" + LCase(toStr(gv(s, "Name")))
  end for
  tt = "M"
  if toStr(x.Type) = "Series" then tt = "S"
  out.titles.push({i: toStr(x.Id), n: toStr(x.Name), t: tt, r: ticksSec(x.RunTimeTicks), y: Int(num(x.ProductionYear)), g: g, s: st})
end sub

function epYearOf(x as object) as integer
  pd = toStr(x.PremiereDate)
  if Len(pd) >= 4 then
    y = Val(Left(pd, 4))
    if y > 0 then return y
  end if
  return Int(num(x.ProductionYear))
end function

sub addEp(x as object, out as object)
  sid = toStr(x.SeriesId)
  sn = Int(num(x.ParentIndexNumber))
  if sid <> "" and sn <> 0 and toStr(x.LocationType) <> "Virtual" then
    if out.eps[sid] = invalid then out.eps[sid] = []
    if sn < 1 then sn = 1
    out.eps[sid].push({i: toStr(x.Id), s: sn, e: Int(num(x.IndexNumber)), n: toStr(x.Name), d: ticksSec(x.RunTimeTicks), y: epYearOf(x)})
  end if
end sub

' fetch a big list a page at a time, so the Roku never holds one enormous reply
function pages(url as string, token as string, size as integer, kind as string, out as object) as boolean
  start = 0
  while true
    m.where = "download " + kind + " " + start.ToStr()
    d = httpJson(url + "&StartIndex=" + start.ToStr() + "&Limit=" + size.ToStr(), token, 60000)
    if d = invalid then return false
    l = toArr(d.Items)
    for each x in l
      if type(x) = "roAssociativeArray" then
        if kind = "t" then addTitle(x, out) else addEp(x, out)
      end if
    end for
    if l.count() < size then return true
    start = start + size
    if start > 200000 then return true
  end while
  return true
end function

function toArr(v as dynamic) as object
  if type(v) = "roArray" then return v
  return []
end function

function httpJson(url as string, token as string, timeoutMs as integer) as dynamic
  port = CreateObject("roMessagePort")
  t = CreateObject("roUrlTransfer")
  t.SetMessagePort(port)
  t.SetUrl(url)
  t.SetCertificatesFile("common:/certs/ca-bundle.crt")
  t.InitClientCertificates()
  t.EnableEncodings(true)
  t.RetainBodyOnError(true)
  t.AddHeader("Accept", "application/json")
  dev = "roku"
  if m.global <> invalid then
    if m.global.devId <> invalid then dev = toStr(m.global.devId)
  end if
  au = "MediaBrowser Client=""TV Home"", Device=""Roku"", DeviceId=""" + dev + """, Version=""1.0.0"", Token=""" + token + """"
  t.AddHeader("Authorization", au)
  t.AddHeader("X-Emby-Authorization", au)
  t.AddHeader("X-Emby-Token", token)
  if not t.AsyncGetToString() then
    m.netErr = "couldn't start the request"
    return invalid
  end if
  msg = wait(timeoutMs, port)
  if type(msg) <> "roUrlEvent" then
    t.AsyncCancel()
    m.netErr = "timed out"
    return invalid
  end if
  code = msg.GetResponseCode()
  if code < 200 or code >= 300 then
    m.netErr = "HTTP " + code.ToStr() + " " + toStr(msg.GetFailureReason())
    return invalid
  end if
  s = msg.GetString()
  if s = invalid or s = "" then
    m.netErr = "empty reply"
    return invalid
  end if
  d = ParseJson(s)
  if d = invalid then m.netErr = "reply wasn't JSON"
  return d
end function

' ---------- Olly's channels, in his order ----------
function rx(p as string) as object
  r = CreateObject("roRegex", p, "i")
  if r = invalid then r = CreateObject("roRegex", "a^", "")
  return r
end function

function buildChannels(L as object) as object
  R = {
    wwe: rx("\bwwe\b|\bwwf\b|wrestlemania|summerslam|royal rumble|survivor series|smackdown|monday night raw|\bnxt\b|money in the bank|elimination chamber|hell in a cell|crown jewel|night of champions|saturday night'?s main event|clash at the castle"),
    aew: rx("\baew\b|all elite wrestling|forbidden door|double or nothing|full gear|all in london"),
    roh: rx("ring of honou?r|\broh\b"),
    wrest: rx("wrestl|\btna\b|impact wrestling|\bnjpw\b|new japan pro|\bwcw\b|\becw\b|\bnwa\b|\bstardom\b"),
    panel: rx("taskmaster|would i lie to you|^qi( xl)?$|8 out of 10 cats|have i got (a little )?(old )?news|never mind the buzzcocks|mock the week|big fat quiz|celebrity juice|a league of their own|shooting stars|the last leg|house of games|insert name here|hypothetical|the unbelievable truth|just a minute|room 101|you have been watching|argumental|was it something i said|sorry,? i didn'?t know|they think it'?s all over|the big narstie|the lateish show|guessable|question of sport|backchat|cats does countdown|richard osman|bring the drama|late night lineup"),
    reality: rx("traitors|love island|big brother|married at first sight|gogglebox|the apprentice|^survivor\b(?! series)|race across the world|i'?m a celebrity|dragons'? den|bake off|strictly come|masterchef|the circle$|too hot to handle|selling sunset|\btowie\b|only way is essex|made in chelsea|geordie shore|below deck|the kardashians|real housewives|squid game: the challenge|ru ?paul|love is blind|banged up|hunted$|the island with|sas:? who dares|celebrity sas"),
    britcom: rx("peep show|inbetweeners|gavin (&|and) stacey|only fools|fawlty towers|blackadder|it crowd|friday night dinner|derry girls|car share|detectorists|alan partridge|i'?m alan|stath lets|brassic|two doors down|mrs\.? brown|not going out|still game|phoenix nights|red dwarf|black books|toast of london|man like mobeen|people just do nothing|bad education|plebs|fleabag|motherland|benidorm|royle family|outnumbered|^miranda$|after life|this country|the thick of it|the office \(uk\)|keeping up appearances|one foot in the grave|dad'?s army|porridge|men behaving badly|vicar of dibley|green wing|the young ones|absolutely fabulous|father ted|mighty boosh|league of gentlemen|little britain|the fast show|w1a|twenty twelve|starstruck|we are lady parts|such brave girls|^big boys$|^(bottom|extras|ghosts|spaced|uncle|cuckoo|rev\.?)$|inside no\.? ?9|the windsors|ladhood|ghosts \(uk\)|white gold|the outlaws|in the long run|semi-detached"),
    uscom: rx("^friends$|seinfeld|^the office( \(us\))?$|parks and rec|brooklyn nine|how i met your|big bang theory|modern family|^frasier$|^cheers$|^scrubs$|arrested development|always sunny|^community$|^new girl$|curb your enthusiasm|the good place|schitt'?s creek|superstore|abbott elementary|30 rock|malcolm in the middle|everybody loves raymond|king of queens|two and a half men|that '?70s show|fresh prince|married\.{0,3} with children|^veep$|silicon valley|what we do in the shadows|ted lasso|young sheldon|the middle$|the goldbergs|the conners|^roseanne$|the neighborhood|ghosts \(us\)|only murders in the building|the bear$"),
    toon: rx("simpsons|family guy|futurama|south park|rick and morty|bob'?s burgers|american dad|^archer|bojack|king of the hill|the cleveland show|solar opposites|big mouth|beavis|f is for family|central park|harley quinn|invincible|boondocks|disenchantment|hazbin|helluva boss|krapopolis|smiling friends|robot chicken|aqua teen|inside job"),
    starwars: rx("star wars|mandalorian|^andor$|obi-wan|boba fett|^ahsoka$|rogue one|^solo\b|the acolyte|skeleton crew"),
    simpsons: rx("simpsons"),
    futurama: rx("futurama"),
    loveisland: rx("love island"),
    takeshi: rx("takeshi|most extreme elimination|\bmxc\b"),
    gWrest: rx("wrestling"),
    gReality: rx("reality"),
    gDocu: rx("documentary"),
    gAnim: rx("animation|anime"),
    gKids: rx("kids|family|children"),
    gComedy: rx("comedy|sitcom"),
    gTalk: rx("talk|news|game ?show|quiz"),
    sWwe: rx("\bwwe\b")
  }
  m.R = R
  T = []
  if type(L.eps) <> "roAssociativeArray" then L.eps = {}
  for each x in toArr(L.titles)
    if type(x) = "roAssociativeArray" then
      if x.t = "M" or L.eps[toStr(x.i)] <> invalid then T.push(x)
    end if
  end for
  defs = [["WWE", "wwe"], ["Pre-2007 WWE", "oldwwe"], ["AEW", "aew"], ["All Other Wrestling", "owrest"], ["Simpsons", "simpsons"], ["Futurama", "futurama"], ["Reality TV", "reality"], ["Love Island TV", "loveisland"], ["Takeshi's Castle", "takeshi"], ["Movies", "movies"], ["Star Wars", "starwars"], ["Documentaries", "docu"], ["Sitcoms", "sitcoms"]]
  cols = ["0xFF9F0AFF", "0x5E5CE6FF", "0x30D158FF", "0xFF375FFF", "0x64D2FFFF", "0xFFD60AFF", "0xBF5AF2FF", "0xFF453AFF", "0x1DB954FF", "0x0A84FFFF"]
  out = []
  for each d in defs
    ids = []
    neps = 0
    for each x in T
      if rule(d[1], x) then
        ids.push(x.i)
        if x.t = "S" then neps = neps + epsFor(d[1], x).count() else neps = neps + 1
      end if
    end for
    if ids.count() >= 2 or neps >= 3 then
      n = out.count() + 1
      out.push({name: d[0], k: d[1], num: n, ids: ids, col: cols[hash(d[0]) mod cols.count()], logo: logoFor(d[0]), pl: invalid})
    end if
  end for
  return out
end function

function isWwe(x as object) as boolean
  return m.R.wwe.IsMatch(x.n) or m.R.sWwe.IsMatch(x.s)
end function

function isWrest(x as object) as boolean
  R = m.R
  return isWwe(x) or R.aew.IsMatch(x.n) or R.roh.IsMatch(x.n) or R.wrest.IsMatch(x.n) or R.gWrest.IsMatch(x.g)
end function

function isReality(x as object) as boolean
  R = m.R
  if isWrest(x) or R.panel.IsMatch(x.n) then return false
  return R.reality.IsMatch(x.n) or R.gReality.IsMatch(x.g)
end function

function isScripted(x as object) as boolean
  R = m.R
  return not R.gDocu.IsMatch(x.g) and not isReality(x) and not R.panel.IsMatch(x.n) and not R.gAnim.IsMatch(x.g) and not R.gTalk.IsMatch(x.g) and not isWrest(x)
end function

function rule(k as string, x as object) as boolean
  R = m.R
  if k = "wwe" then return isWwe(x)
  if k = "oldwwe" then
    if not isWwe(x) then return false
    if x.t = "M" then
      y = x.y
      if y <= 0 then y = yearIn(x.n)
      return isOld(y)
    end if
    return epsFor("oldwwe", x).count() > 0
  end if
  if k = "aew" then return R.aew.IsMatch(x.n)
  if k = "owrest" then return isWrest(x) and not isWwe(x) and not R.aew.IsMatch(x.n)
  if k = "simpsons" then return R.simpsons.IsMatch(x.n)
  if k = "futurama" then return R.futurama.IsMatch(x.n)
  if k = "reality" then return isReality(x)
  if k = "loveisland" then return R.loveisland.IsMatch(x.n)
  if k = "takeshi" then return R.takeshi.IsMatch(x.n)
  if k = "movies" then return x.t = "M" and not isWrest(x)
  if k = "starwars" then return R.starwars.IsMatch(x.n)
  if k = "docu" then return R.gDocu.IsMatch(x.g)
  if k = "sitcoms" then
    if x.t <> "S" or R.panel.IsMatch(x.n) then return false
    if R.britcom.IsMatch(x.n) or R.uscom.IsMatch(x.n) then return true
    toon = R.toon.IsMatch(x.n) or (R.gAnim.IsMatch(x.g) and not R.gKids.IsMatch(x.g))
    return R.gComedy.IsMatch(x.g) and isScripted(x) and not toon
  end if
  return false
end function

' ---------- the old days (Pre-2007 WWE) ----------
function isOld(y as integer) as boolean
  return y > 1900 and y < 2007
end function

function yearIn(t as string) as integer
  r = CreateObject("roRegex", "\b(19[5-9][0-9]|20[0-2][0-9])\b", "")
  mm = r.Match(t)
  if mm.count() > 1 then return Val(mm[1])
  return 0
end function

function epYear(e as object) as integer
  y = Int(num(e.y))
  if y > 0 then return y
  y = yearIn(toStr(e.n))
  if y > 0 then return y
  sn = Int(num(e.s))
  if sn > 1950 and sn < 2100 then return sn
  return 0
end function

' the episodes a channel plays from a series (all of them, or only pre-2007 ones)
function epsFor(k as string, x as object) as object
  all = m.lib.eps[toStr(x.i)]
  if all = invalid then return []
  if k <> "oldwwe" then return all
  dated = false
  for each ep in all
    if epYear(ep) > 0 then dated = true
  end for
  out = []
  for each ep in all
    if dated then
      if isOld(epYear(ep)) then out.push(ep)
    else if isOld(Int(num(x.y))) then
      out.push(ep)
    end if
  end for
  return out
end function

function logoFor(name as string) as string
  k = LCase(name)
  r = CreateObject("roRegex", "[^a-z0-9]+", "")
  k = r.ReplaceAll(k, "")
  known = {wwe: 1, pre2007wwe: 1, aew: 1, allotherwrestling: 1, simpsons: 1, futurama: 1, realitytv: 1, loveislandtv: 1, takeshiscastle: 1, movies: 1, starwars: 1, documentaries: 1, sitcoms: 1}
  if known[k] <> invalid then return "pkg:/images/jl_" + k + ".png"
  return ""
end function

' ---------- schedules ----------
' small, overflow-safe string hash (plain 32-bit maths, same on every Roku)
function hash(s as string) as integer
  h = 7
  b = CreateObject("roByteArray")
  b.FromAsciiString(s)
  for each c in b
    h = (h * 31 + c) mod 2147483
  end for
  return h
end function

sub seed(v as integer)
  m.rs = (v mod 2147483646) + 1
end sub

' Park-Miller random number, Schrage's trick so nothing overflows
function rnum() as double
  hi = m.rs \ 127773
  lo = m.rs mod 127773
  s = 16807 * lo - 2836 * hi
  if s <= 0 then s = s + 2147483647
  m.rs = s
  return Cdbl(s) / Cdbl(2147483647)
end function

' every title spread evenly across one long loop, series kept in episode order
function plan(c as object) as object
  if c.pl <> invalid then return c.pl
  L = m.lib
  by = {}
  for each x in L.titles
    by[x.i] = x
  end for
  seq = []
  for each id in c.ids
    x = by[id]
    if x <> invalid then
      seed(hash(c.name + "|" + id))
      rnum()
      if x.t = "M" then
        d = x.r
        if d <= 0 then d = 6000
        seq.push({p: rnum(), x: x, e: invalid, d: d})
      else
        E = epsFor(toStr(c.k), x)
        ne = E.count()
        if ne > 0 then
          ' episodes in a random order (fixed per channel, so the schedule stays put)
          ix = []
          for k = 0 to ne - 1
            ix.push(k)
          end for
          for k = ne - 1 to 1 step -1
            j = Int(rnum() * (k + 1))
            if j > k then j = k
            tmp = ix[k]
            ix[k] = ix[j]
            ix[j] = tmp
          end for
          n = ne
          if n > 400 then n = 400
          for k = 0 to n - 1
            ep = E[ix[k]]
            d = ep.d
            if d <= 0 then d = x.r
            if d <= 0 then d = 1800
            seq.push({p: rnum(), x: x, e: ep, d: d})
          end for
        end if
      end if
    end if
  end for
  seq.SortBy("p")
  cum = [Cdbl(0)]
  tot = Cdbl(0)
  for each q in seq
    tot = tot + q.d
    cum.push(tot)
  end for
  if tot <= 0 then tot = 1
  c.pl = {seq: seq, cum: cum, total: tot}
  return c.pl
end function

function at(c as object, t as integer) as object
  pl = plan(c)
  tot = pl.total
  x = Cdbl(t - m.EPOCH)
  ps = x - Int(x / tot) * tot
  if ps < 0 then ps = ps + tot
  lo = 0
  hi = pl.seq.count() - 1
  while lo < hi
    md = Int((lo + hi + 1) / 2)
    if pl.cum[md] <= ps then lo = md else hi = md - 1
  end while
  return {i: lo, off: Int(ps - pl.cum[lo])}
end function

function entry(c as object, i as integer) as object
  q = plan(c).seq
  n = q.count()
  return q[((i mod n) + n) mod n]
end function

function epLine(q as object) as string
  if q.e = invalid then
    if q.x.y > 0 then return q.x.y.ToStr() + " · Film"
    return "Film"
  end if
  s = "S" + q.e.s.ToStr() + ", E" + q.e.e.ToStr()
  if q.e.n <> "" then s = s + " · " + q.e.n
  return s
end function

function shortLine(q as object) as string
  if q.e = invalid then
    if q.x.y > 0 then return q.x.n + " (" + q.x.y.ToStr() + ")"
    return q.x.n
  end if
  return q.x.n + " · S" + q.e.s.ToStr() + " E" + q.e.e.ToStr()
end function

function info(q as object, s as integer) as object
  id = q.x.i
  if q.e <> invalid then id = q.e.i
  return {title: q.x.n, ep: epLine(q), line: shortLine(q), s: s, e: s + q.d, sid: q.x.i, id: id, movie: (q.e = invalid), item: itemOf(q)}
end function

function listAll() as object
  now = nowSec()
  out = []
  for each c in m.ch
    a = at(c, now)
    out.push({name: c.name, num: c.num, col: c.col, logo: c.logo, now: info(entry(c, a.i), now - a.off)})
  end for
  return out
end function

function slotList(i as integer, k as integer) as object
  out = []
  if i < 0 or i >= m.ch.count() then return out
  c = m.ch[i]
  now = nowSec()
  a = at(c, now)
  s = now - a.off
  for j = 0 to k - 1
    q = entry(c, a.i + j)
    out.push(info(q, s))
    s = s + q.d
  end for
  return out
end function

function itemOf(q as object) as object
  x = q.x
  if q.e = invalid then return {Id: x.i, Type: "Movie", Name: x.n, ProductionYear: x.y, RunTimeTicks: Cdbl(x.r) * 10000000}
  e = q.e
  return {Id: e.i, Type: "Episode", Name: e.n, SeriesName: x.n, SeriesId: x.i, ParentIndexNumber: e.s, IndexNumber: e.e, RunTimeTicks: Cdbl(e.d) * 10000000}
end function

function play(i as integer, idx as integer, off as integer) as object
  c = m.ch[i]
  n = plan(c).seq.count()
  q = entry(c, idx)
  if off < 0 then off = 0
  return {ok: true, i: i, idx: ((idx mod n) + n) mod n, off: off, n: m.ch.count(), name: c.name, num: c.num, item: itemOf(q)}
end function

' tune in: whatever is on now, part-way through (or the next thing if this one's nearly over)
function tune(i as integer) as object
  if i < 0 or i >= m.ch.count() then return {ok: false}
  c = m.ch[i]
  a = at(c, nowSec())
  if entry(c, a.i).d - a.off < 45 then return play(i, a.i + 1, 0)
  return play(i, a.i, a.off)
end function

' the programme finished: carry on with the schedule
function advance(i as integer, idx as integer) as object
  if i < 0 or i >= m.ch.count() then return {ok: false}
  c = m.ch[i]
  n = plan(c).seq.count()
  a = at(c, nowSec())
  dist = (((a.i - idx) mod n) + n) mod n
  if dist = 0 or dist > n - 5 then return play(i, idx + 1, 0)
  return play(i, a.i, a.off)
end function

' ---------- the guide: every channel's programmes between ws and ws + span ----------
function grid(ws as integer, span as integer) as object
  out = []
  we = ws + span
  for ci = 0 to m.ch.count() - 1
    c = m.ch[ci]
    a = at(c, ws)
    idx = a.i
    st = ws - a.off
    progs = []
    k = 0
    while st < we and k < 40
      q = entry(c, idx)
      se = ""
      if q.e <> invalid then
        se = "S" + q.e.s.ToStr() + " E" + q.e.e.ToStr()
      else if q.x.y > 0 then
        se = q.x.y.ToStr()
      end if
      id = q.x.i
      if q.e <> invalid then id = q.e.i
      progs.push({n: q.x.n, se: se, ep: epLine(q), s: st, e: st + q.d, idx: idx, sid: q.x.i, id: id, movie: (q.e = invalid), item: itemOf(q)})
      st = st + q.d
      idx = idx + 1
      k = k + 1
    end while
    out.push({name: c.name, num: c.num, col: c.col, logo: c.logo, p: progs})
  end for
  return {ok: true, ws: ws, span: span, ch: out}
end function
