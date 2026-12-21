' Midnight home (same layout as the Fire Stick's Midnight theme):
' the top bar lives in MainScene; this page draws the sliding showcase and the rows under it.
' Moving down into the rows swaps the showcase for the details of the poster you're on.
sub init()
  try
    setup()
  catch e
    m.global.bootErr = "MidHome init: " + errText(e)
  end try
end sub

sub setup()
  m.blocks = []
  m.alts = {}
  ' faded backdrop behind the details panel (only while you're in the rows)
  m.bgG = grp(m.top, 440, 0)
  m.bgG.opacity = 0
  m.bgP = pic(m.bgG, 0, 0, 1480, 780, "scaleToZoom")
  m.bgP.loadWidth = 1480
  m.bgP.loadHeight = 780
  m.bgP.opacity = 0.6
  f = pic(m.bgG, 0, 0, 1480, 780, "scaleToFill")
  f.uri = "pkg:/images/md_bgfade.png"
  ' showcase
  m.hero = grp(m.top, 80, 124)
  ' nothing shows to the left of the showcase (the ring sits just outside it)
  m.hero.clippingRect = [-8, -8, 1860, 520]
  m.track = grp(m.hero)
  m.ring = edge(m.hero, "ring33", -5, -5, 1398, 510, "0xFFFFFFFF")
  m.ring.opacity = 0
  m.dots = grp(m.top, 80, 644)
  ' details panel for the poster you're on
  m.infoG = grp(m.top, 80, 30)
  m.infoG.opacity = 0
  m.info = mkInfo(m.infoG, 510, 1150, false)
  ' rows
  m.rowsG = grp(m.top, 0, 690)
  m.msg = lbl(m.top, 80, 700, "", 26, "r", "0x8D96B8FF", 1700)
  m.rows = []
  m.slides = []
  m.slideN = []
  m.dotN = []
  m.infoKey = ""
  m.want = 0
  m.res = {}
  m.slide = 0
  m.cur = 0
  m.has = false
  m.loaded = false
  m.data = invalid
  m.rot = mkTimer(9, "onRot", true)
  ' if the library is slow, show what has arrived after a few seconds
  m.late = mkTimer(6, "onLate")
  m.live = m.global.live
  m.live.observeField("state", "onLive")
  m.top.observeField("focusedChild", "onFocusChg")
end sub

' ---------- page interface ----------
function activate(p as dynamic) as dynamic
  mark("home load")
  try
    if not m.loaded or isTrue(gv(p, "force")) then load()
    restart(m.rot)
  catch e
    m.global.bootErr = "MidHome start: " + errText(e)
  end try
  return invalid
end function

function onReturn(p as dynamic) as dynamic
  try
    return onReturnNow(p)
  catch e
    m.global.bootErr = m.global.bootErr + " MidHome onReturn: " + errText(e)
    m.msg.text = "Home error: " + errText(e)
  end try
  return false
end function

function onReturnNow(p as dynamic) as dynamic
  load()
  return invalid
end function

function reset(p as dynamic) as dynamic
  m.loaded = false
  return invalid
end function

function blur(p as dynamic) as dynamic
  try
    return blurNow(p)
  catch e
    m.global.bootErr = m.global.bootErr + " MidHome blur: " + errText(e)
    m.msg.text = "Home error: " + errText(e)
  end try
  return false
end function

function blurNow(p as dynamic) as dynamic
  m.has = false
  for each r in m.rows
    r.row.callFunc("blurRow", {})
  end for
  m.cur = 0
  paint()
  return invalid
end function

function takeFocus(p as dynamic) as dynamic
  try
    return takeFocusNow(p)
  catch e
    m.global.bootErr = m.global.bootErr + " MidHome takeFocus: " + errText(e)
    m.msg.text = "Home error: " + errText(e)
  end try
  return false
end function

function takeFocusNow(p as dynamic) as dynamic
  if m.slides.count() = 0 then return false
  m.cur = 0
  m.top.setFocus(true)
  m.has = true
  paint()
  return true
end function

sub onFocusChg()
  if not m.top.isInFocusChain() and m.has then
    m.has = false
    paint()
  end if
end sub

' ---------- data ----------
sub load()
  m.loaded = true
  if not jfOn() then
    m.data = {resume: [], next: [], movies: [], shows: [], rec: [], err: "setup"}
    safeBuild()
    return
  end if
  a = acct()
  f = "&Fields=Overview,Genres,ProductionYear,ChildCount,RunTimeTicks,ParentBackdropItemId,OfficialRating,CommunityRating&ImageTypeLimit=1&EnableImageTypes=Primary,Backdrop,Thumb,Logo"
  m.res = {}
  m.want = 5
  if m.data = invalid then m.msg.text = "Loading your library…"
  restart(m.late)
  jf("resume", "/Users/" + a.uid + "/Items/Resume?Limit=16&IncludeItemTypes=Movie,Episode&MediaTypes=Video" + f)
  jf("next", "/Shows/NextUp?UserId=" + a.uid + "&Limit=16" + f)
  jf("movies", "/Users/" + a.uid + "/Items/Latest?IncludeItemTypes=Movie&Limit=20" + f)
  jf("shows", "/Users/" + a.uid + "/Items/Latest?IncludeItemTypes=Series&Limit=20" + f)
  jf("rec", "/Users/" + a.uid + "/Items?IncludeItemTypes=Movie,Series&Recursive=true&SortBy=Random&Filters=IsUnplayed&Limit=20" + f)
end sub

sub onApi(e as object)
  if not apiFresh(e) then return
  r = e.getData()
  d = r.data
  if type(d) = "roAssociativeArray" then d = d.Items
  if type(d) <> "roArray" then d = []
  m.res[r.kind] = {ok: r.ok, items: d, code: r.code}
  m.want = m.want - 1
  if m.want > 0 then return
  m.late.control = "stop"
  useRes()
end sub

sub onLate()
  if m.want > 0 and m.data = invalid then useRes()
end sub

sub useRes()
  out = {err: ""}
  failed = 0
  auth = false
  for each k in ["resume", "next", "movies", "shows", "rec"]
    x = m.res[k]
    if x = invalid then x = {ok: false, items: [], code: 0}
    if not x.ok then
      failed = failed + 1
      if x.code = 401 then auth = true
    end if
    out[k] = x.items
  end for
  if failed = 5 then
    if auth then out.err = "auth" else out.err = "offline"
    scene().callFunc("counts", {conn: "err"})
  else
    scene().callFunc("counts", {conn: "ok"})
  end if
  m.data = out
  safeBuild()
end sub

' anything going wrong shows on screen instead of leaving the page empty
sub safeBuild()
  try
    m.msg.text = ""
    build()
  catch e
    m.msg.text = "Home couldn't load: " + errText(e)
    print "MidHome build error: "; e.message
  end try
end sub

sub onLive()
  if m.top.visible and m.data <> invalid then safeBuild()
end sub

' ---------- build ----------
sub build()
  d = m.data
  ' showcase: what you're watching, then new and recommended
  seen = {}
  sl = []
  takeSl(sl, seen, d.resume, 2)
  takeSl(sl, seen, d.next, 1)
  takeSl(sl, seen, d.movies, 2)
  takeSl(sl, seen, d.rec, 3)
  takeSl(sl, seen, d.shows, 2)
  if sl.count() = 0 then
    t = "Connect your Jellyfin server"
    if d.err = "auth" then t = "Jellyfin sign-in expired"
    if d.err = "offline" then t = "Can't reach Jellyfin"
    sl.push({demo: true, title: t, kick: "Get started", ov: "Your films and shows will appear here with posters, ratings and more. Press OK to open Settings."})
  end if
  m.slides = sl
  if m.slide >= sl.count() then m.slide = 0
  buildSlides()
  ' rows
  rows = []
  addRow(rows, "resume", "Continue Watching", "", d.resume, "poster")
  addRow(rows, "next", "Next Up", "", d.next, "wide")
  if ipOn() then rows.push(liveRow())
  addRow(rows, "movies", "Recently Added Movies", "", d.movies, "poster")
  addRow(rows, "shows", "Recently Added Shows", "", d.shows, "poster")
  addRow(rows, "rec", "Recommended for You", "From your library", d.rec, "poster")
  buildRows(rows)
  if m.cur > m.rows.count() then m.cur = 0
  paint()
end sub

sub takeSl(sl as object, seen as object, list as object, n as integer)
  k = 0
  for each it in list
    if k >= n or sl.count() >= 7 then return
    key = toStr(it.SeriesId)
    if key = "" then key = toStr(it.Id)
    if seen[key] = invalid then
      seen[key] = true
      c = jfCard(it)
      sl.push(c)
      k = k + 1
    end if
  end for
end sub

sub addRow(rows as object, id as string, title as string, sb as string, list as object, shape as string)
  if list.count() = 0 then return
  cards = []
  items = []
  for each it in list
    c = jfCard(it)
    cards.push(c)
    rate = ""
    cr = num(it.CommunityRating)
    if cr > 0 then rate = "★ " + fmt1(cr)
    if shape = "wide" then
      ep = toStr(it.Type) = "Episode"
      sid = toStr(it.SeriesId)
      if sid = "" then sid = toStr(it.Id)
      bid = toStr(it.ParentBackdropItemId)
      if bid = "" then bid = sid
      tag = ""
      meta = toStr(it.Name)
      if ep then
        s = toStr(it.ParentIndexNumber)
        if s = "" then s = "1"
        e = toStr(it.IndexNumber)
        if e = "" then e = "?"
        tag = "S" + s + " · E" + e
        imgs = [jfImg(it.Id, "Primary", 640), jfImg(bid, "Backdrop", 640), jfImg(it.Id, "Thumb", 640)]
      else
        imgs = [jfImg(it.Id, "Backdrop", 640), jfImg(it.Id, "Thumb", 640)]
      end if
      items.push({ui: "card", w: 400, h: 225, r: 20, title: c.title, meta: meta, img: imgs, pct: c.pct, tag: tag, tsize: 20, tweight: "b", msize: 16, tmt: 12, tmove: 9, mcol: "0x6F7AA3FF"})
    else
      items.push({ui: "card", w: 200, h: 300, r: 14, title: c.title, meta: posterSub(it), img: [jfImg(tallId(it), "Primary", 400)], pct: c.pct, rate: rate, tsize: 20, tweight: "b", msize: 16, tmt: 12, tmove: 9, mcol: "0x6F7AA3FF"})
    end if
  end for
  rows.push({id: id, title: title, sb: sb, items: items, cards: cards, shape: shape})
end sub

function tallId(it as object) as string
  sid = toStr(it.SeriesId)
  if sid = "" then sid = toStr(it.Id)
  return sid
end function

function posterSub(it as object) as string
  if toStr(it.Type) = "Episode" then
    return "S" + toStr(it.ParentIndexNumber) + " · E" + toStr(it.IndexNumber) + " · " + toStr(it.Name)
  end if
  g = ""
  gs = gv(it, "Genres")
  if gs <> invalid then
    if gs.count() > 0 then g = toStr(gs[0])
  end if
  return joinDot([toStr(it.ProductionYear), g])
end function

function fmt1(v as float) as string
  t = Int(v * 10 + 0.5)
  return Int(t / 10).ToStr() + "." + (t mod 10).ToStr()
end function

' IPTV channels: recently watched and favourites, then the guide
function liveRow() as object
  items = []
  cards = []
  seen = {}
  for each grpL in [liveRecents(), liveFavs()]
    for each s in grpL
      id = toStr(s.id)
      if seen[id] = invalid and items.count() < 20 then
        seen[id] = true
        items.push({ui: "chan", title: toStr(s.n), logo: toStr(s.i), meta: ""})
        cards.push({kind: "live", s: s})
      end if
    end for
  end for
  items.push({ui: "chan", go: true, title: "IPTV Guide"})
  cards.push({kind: "guide"})
  return {id: "live", title: "IPTV channels", sb: "Recently watched & favourites", items: items, cards: cards, shape: "chan"}
end function

sub buildRows(rows as object)
  old = {}
  for each r in m.rows
    old[r.id] = r.row.focused
  end for
  m.rowsG.removeChildrenIndex(m.rowsG.getChildCount(), 0)
  m.rows = []
  y = 0
  for each r in rows
    g = grp(m.rowsG, 0, y)
    h3 = lbl(g, 80, 0, r.title, 27, "b", "0xF4F6FFFF")
    if r.sb <> "" then lbl(g, 80 + textW(h3) + 14, 7, r.sb, 19, "s", "0x6F7AA3FF")
    rw = CreateObject("roSGNode", "Row")
    rw.padL = 80
    rw.gap = 26
    rw.zoom = 1.07
    rw.translation = [0, 50]
    g.appendChild(rw)
    if old[r.id] <> invalid then rw.index = old[r.id]
    rw.items = r.items
    rw.id = "row_" + m.rows.count().ToStr()
    rw.observeField("selected", "onPick")
    rw.observeField("focused", "onRowFocus")
    h = 300 + 70
    if r.shape = "wide" then h = 225 + 70
    if r.shape = "chan" then h = 112 + 20
    r.g = g
    r.row = rw
    r.y = y
    m.rows.push(r)
    y = y + 50 + h + 40
  end for
end sub

' ---------- the showcase ----------
sub buildSlides()
  m.track.removeChildrenIndex(m.track.getChildCount(), 0)
  m.blocks = []
  m.blocks.push(m.info)
  m.slideN = []
  m.alts = {}
  for i = 0 to m.slides.count() - 1
    c = m.slides[i]
    g = grp(m.track, i * 1416, 0)
    rbox(g, 0, 0, 1388, 500, 29, "0x121A38FF")
    if not isTrue(c.demo) then
      bp = mpic(g, 0, 0, 1388, 500)
      bp.id = "s" + i.ToStr()
      c.bp = bp
    end if
    sh = pic(g, 0, 0, 1388, 500, "scaleToFill")
    sh.uri = "pkg:/images/md_slshade.png"
    tx = 56
    if not isTrue(c.demo) then
      rbox(g, 56, 152, 200, 300, 14, "0x161E3CFF")
      pp = mpic(g, 56, 152, 200, 300)
      pp.id = "p" + i.ToStr()
      c.pp = pp
      tx = 298
    end if
    tg = grp(g, tx, 0)
    b = mkInfo(tg, 452, 940, true)
    setInfo(b, c)
    g.opacity = 0.4
    g.visible = false
    c.imgOn = false
    m.slideN.push(g)
  end for
  m.dots.removeChildrenIndex(m.dots.getChildCount(), 0)
  m.dotN = []
  if m.slides.count() > 1 then
    for i = 0 to m.slides.count() - 1
      m.dotN.push(rbox(m.dots, i * 52, 0, 44, 5, 3, "0x28325AFF"))
    end for
  end if
end sub

sub slideImgs(i as integer)
  c = m.slides[i]
  if isTrue(c.imgOn) then return
  c.imgOn = true
  if c.bp <> invalid then setImg(c.bp, c.bp.id, c.wide)
  if c.pp <> invalid then setImg(c.pp, c.pp.id, c.tall)
end sub

sub setImg(po as object, id as string, list as dynamic)
  alts = []
  if type(list) = "roArray" then
    for each u in list
      if toStr(u) <> "" then alts.push(u)
    end for
  end if
  if alts.count() = 0 then
    po.visible = false
    return
  end if
  po.id = id
  m.alts[id] = {l: alts, i: 0}
  po.observeField("loadStatus", "onImg")
  po.uri = alts[0]
end sub

sub onImg(e as object)
  if e.getData() <> "failed" then return
  po = e.getRoSGNode()
  a = m.alts[po.id]
  if a = invalid then return
  a.i = a.i + 1
  if a.i < a.l.count() then po.uri = a.l[a.i] else po.visible = false
end sub

' ---------- kicker · title (or logo) · chips · overview · buttons, stacked up from the bottom ----------
function mkInfo(parent as object, bottom as integer, w as integer, btns as boolean) as object
  b = {g: parent, bottom: bottom, w: w, idx: m.blocks.count()}
  b.kick = lbl(parent, 0, 0, "", 19, "b", "0x8FA8FFFF", w)
  b.ttl = lbl(parent, 0, 0, "", 62, "b", "0xF4F6FFFF", w)
  b.ttl.wrap = true
  b.ttl.maxLines = 2
  b.logo = pic(parent, 0, 0, 620, 130, "scaleToFit")
  b.logo.visible = false
  b.logo.id = "lg" + b.idx.ToStr()
  b.logo.observeField("loadStatus", "onLogo")
  b.chips = grp(parent)
  b.ov = lbl(parent, 0, 0, "", 21, "r", "0xB5BDDBFF", 880)
  b.ov.wrap = true
  b.ov.maxLines = 3
  b.ov.lineSpacing = 8
  b.btns = invalid
  if btns then b.btns = grp(parent)
  m.blocks.push(b)
  return b
end function

sub setInfo(b as object, c as object)
  b.logoOn = false
  b.logo.visible = false
  b.ttl.visible = true
  b.kick.text = UCase(infoKick(c))
  b.ttl.text = toStr(c.title)
  b.ov.text = ""
  if c.item <> invalid then b.ov.text = toStr(c.item.Overview)
  if isTrue(c.demo) then b.ov.text = toStr(c.ov)
  if c.ovText <> invalid then b.ov.text = c.ovText
  ' chips
  b.chips.removeChildrenIndex(b.chips.getChildCount(), 0)
  x = 0
  for each ch in infoChips(c)
    l = lbl(invalid, 15, 4, ch.t, 19, "b", "0xD3DAF7FF")
    w = textW(l) + 30
    if ch.k = "a" then
      rbox(b.chips, x, 0, w, 32, 16, "0x4F7CFFFF")
      l.color = "0xFFFFFFFF"
    else if ch.k = "l" then
      rbox(b.chips, x, 0, w, 32, 16, "0x30D1582E")
      l.color = "0x7EF0A0FF"
    else if ch.k = "o" then
      edge(b.chips, "thin16", x, 0, w, 32, "0xFFFFFF59")
    else
      rbox(b.chips, x, 0, w, 32, 16, "0xFFFFFF1A")
    end if
    l.translation = [x + 15, 4]
    b.chips.appendChild(l)
    x = x + w + 10
  end for
  ' buttons (showcase only)
  if b.btns <> invalid then
    b.btns.removeChildrenIndex(b.btns.getChildCount(), 0)
    t = "Play"
    if isTrue(c.demo) then t = "Open Settings"
    if num(c.pct) > 1 and num(c.pct) < 98 then t = "Resume"
    x = 0
    w = mdBtn(b.btns, x, t, true)
    if not isTrue(c.demo) then mdBtn(b.btns, x + w + 12, "OK  Details · ▶ Play", false)
  end if
  ' logo replaces the title once it loads
  lu = toStr(c.logo)
  if lu <> "" and not isTrue(c.demo) then
    b.logoUri = lu
    b.logo.width = 620
    b.logo.height = 130
    if b.logo.uri = lu and b.logo.loadStatus = "ready" then
      fitLogo(b)
    else
      b.logo.uri = lu
    end if
  else
    b.logoUri = ""
  end if
  stackInfo(b)
end sub

function mdBtn(parent as object, x as integer, t as string, primary as boolean) as integer
  g = grp(parent, x, 0)
  ix = 24
  if primary then ix = 50
  l = lbl(invalid, ix, 12, t, 20, "b", "0xE6EAFFFF")
  w = ix + textW(l) + 24
  if primary then
    rbox(g, 0, 0, w, 48, 24, "0xFFFFFFFF")
    icon(g, "play", 22, 15, 18, "0x0A0F24FF")
    l.color = "0x0A0F24FF"
  else
    rbox(g, 0, 0, w, 48, 24, "0xFFFFFF24")
  end if
  g.appendChild(l)
  return w
end function

sub stackInfo(b as object)
  y = b.bottom
  if b.btns <> invalid then
    y = y - 48
    b.btns.translation = [0, y]
    y = y - 22
  end if
  if b.ov.text <> "" then
    h = Int(b.ov.boundingRect().height)
    y = y - h
    b.ov.translation = [0, y]
    y = y - 14
  end if
  if b.chips.getChildCount() > 0 then
    y = y - 32
    b.chips.translation = [0, y]
    y = y - 16
  end if
  if b.logoOn then
    y = y - Int(b.logo.height)
    b.logo.translation = [0, y]
  else
    h = Int(b.ttl.boundingRect().height)
    y = y - h
    b.ttl.translation = [0, y]
  end if
  if b.kick.text <> "" then
    y = y - 14 - 24
    b.kick.translation = [0, y]
  end if
end sub

sub onLogo(e as object)
  po = e.getRoSGNode()
  b = m.blocks[Val(Mid(po.id, 3))]
  if b = invalid then return
  if e.getData() = "ready" and po.uri = b.logoUri then fitLogo(b)
end sub

sub fitLogo(b as object)
  po = b.logo
  bw = po.bitmapWidth
  bh = po.bitmapHeight
  if bw <= 0 or bh <= 0 then return
  s = 620 / bw
  if 130 / bh < s then s = 130 / bh
  po.width = Int(bw * s)
  po.height = Int(bh * s)
  po.visible = true
  b.ttl.visible = false
  b.logoOn = true
  stackInfo(b)
end sub

function infoKick(c as object) as string
  if c.kick <> invalid then return c.kick
  it = c.item
  if it = invalid then return ""
  ud = gv(it, "UserData")
  ppos = num(gv(ud, "PlaybackPositionTicks"))
  if toStr(it.Type) = "Episode" then
    if ppos > 0 then return "Continue watching · " + toStr(it.Name)
    return "Next up · " + toStr(it.Name)
  end if
  if ppos > 0 then return "Continue watching"
  if toStr(it.Type) = "Series" then return "Series"
  return "Movie"
end function

function infoChips(c as object) as object
  out = []
  if c.chips <> invalid then return c.chips
  it = c.item
  if it = invalid then return out
  ep = toStr(it.Type) = "Episode"
  ud = gv(it, "UserData")
  cr = num(it.CommunityRating)
  if cr > 0 then out.push({t: "★ " + fmt1(cr), k: "a"})
  if ep then
    s = toStr(it.ParentIndexNumber)
    if s = "" then s = "1"
    out.push({t: "S" + s + " · E" + toStr(it.IndexNumber), k: ""})
  end if
  if toStr(it.ProductionYear) <> "" then out.push({t: toStr(it.ProductionYear), k: ""})
  gs = gv(it, "Genres")
  if gs <> invalid then
    n = 0
    for each g in gs
      if n < 2 then out.push({t: toStr(g), k: ""})
      n = n + 1
    end for
  end if
  cc = Int(num(it.ChildCount))
  if toStr(it.Type) = "Series" and cc > 0 then
    if cc = 1 then out.push({t: "1 season", k: ""}) else out.push({t: cc.ToStr() + " seasons", k: ""})
  else if num(it.RunTimeTicks) > 0 then
    out.push({t: dur(ticksSec(it.RunTimeTicks)), k: ""})
  end if
  if toStr(it.OfficialRating) <> "" then out.push({t: toStr(it.OfficialRating), k: "o"})
  ppos = num(gv(ud, "PlaybackPositionTicks"))
  rt = num(it.RunTimeTicks)
  if ppos > 0 and rt > 0 and not isTrue(gv(ud, "Played")) then
    remain = rt - ppos
    if remain > 600000000 then out.push({t: dur(ticksSec(remain)) + " left", k: "l"})
  else if isTrue(gv(ud, "Played")) then
    out.push({t: "✓ Watched", k: ""})
  else if toStr(it.Type) = "Series" and num(gv(ud, "UnplayedItemCount")) > 0 then
    out.push({t: Int(num(gv(ud, "UnplayedItemCount"))).ToStr() + " unwatched", k: "l"})
  end if
  return out
end function

' ---------- painting ----------
sub paint()
  try
    paintNow()
  catch e
    m.msg.text = "Home error: " + errText(e)
    print "MidHome paint error: "; errText(e)
  end try
end sub

sub paintNow()
  deep = m.cur > 0
  ' only the slides beside the one showing are drawn (big masked pictures are heavy on a Roku)
  n = m.slideN.count()
  for i = 0 to n - 1
    near = (i = m.slide) or (i = (m.slide + 1) mod n) or (i = (m.slide + n - 1) mod n)
    m.slideN[i].visible = near
    if near then slideImgs(i)
    if i = m.slide then tween(m.slideN[i], "opacity", 1.0, 0.4) else tween(m.slideN[i], "opacity", 0.4, 0.4)
  end for
  for i = 0 to m.dotN.count() - 1
    if i = m.slide then m.dotN[i].blendColor = "0x4F7CFFFF" else m.dotN[i].blendColor = "0x28325AFF"
  end for
  tween(m.track, "translation", [-m.slide * 1416, 0], 0.45)
  if m.has and m.cur = 0 then tween(m.ring, "opacity", 1.0, 0.2) else tween(m.ring, "opacity", 0.0, 0.2)
  if deep then
    tween(m.hero, "opacity", 0.0, 0.4)
    tween(m.hero, "translation", [80, 34], 0.45)
    tween(m.dots, "opacity", 0.0, 0.4)
    tween(m.infoG, "opacity", 1.0, 0.35)
    tween(m.infoG, "translation", [80, 0], 0.45)
    tween(m.bgG, "opacity", 1.0, 0.4)
    r = m.rows[m.cur - 1]
    tween(m.rowsG, "translation", [0, 556 - r.y], 0.45)
    for i = 0 to m.rows.count() - 1
      if i < m.cur - 1 then tween(m.rows[i].g, "opacity", 0.0, 0.3) else tween(m.rows[i].g, "opacity", 1.0, 0.3)
    end for
    showInfo()
  else
    tween(m.hero, "opacity", 1.0, 0.4)
    tween(m.hero, "translation", [80, 124], 0.45)
    tween(m.dots, "opacity", 1.0, 0.4)
    tween(m.infoG, "opacity", 0.0, 0.35)
    tween(m.infoG, "translation", [80, 30], 0.45)
    tween(m.bgG, "opacity", 0.0, 0.4)
    tween(m.rowsG, "translation", [0, 690], 0.45)
    for each r in m.rows
      tween(r.g, "opacity", 1.0, 0.3)
    end for
  end if
  restart(m.rot)
end sub

function curCard() as dynamic
  if m.cur = 0 then return m.slides[m.slide]
  r = m.rows[m.cur - 1]
  return r.cards[r.row.focused]
end function

sub showInfo()
  c = curCard()
  if c = invalid then return
  key = toStr(c.kind) + toStr(c.id) + toStr(c.title)
  if c.s <> invalid then key = key + toStr(c.s.id)
  if key = m.infoKey then return
  m.infoKey = key
  if c.kind = "live" then
    setInfo(m.info, {title: toStr(c.s.n), kick: "Live TV", chips: [{t: "● Live", k: "l"}], ovText: "Press OK to watch."})
    m.bgP.uri = ""
  else if c.kind = "guide" then
    setInfo(m.info, {title: "IPTV Guide", kick: "Live TV", chips: [], ovText: "Every channel, by category, with what's on."})
    m.bgP.uri = ""
  else
    setInfo(m.info, c)
    if c.wide <> invalid then m.bgP.uri = c.wide[0]
  end if
end sub

sub onRowFocus()
  if m.cur > 0 then showInfo()
end sub

' the showcase moves on by itself
sub onRot()
  if m.slides.count() > 1 and m.top.visible and m.cur = 0 then
    m.slide = (m.slide + 1) mod m.slides.count()
    paint()
  end if
end sub

' ---------- keys ----------
sub moveTo(n as integer)
  if n < 0 or n > m.rows.count() then return
  if m.cur > 0 then m.rows[m.cur - 1].row.callFunc("blurRow", {})
  m.cur = n
  m.infoKey = ""
  if n = 0 then
    m.top.setFocus(true)
    m.has = true
  else
    m.rows[n - 1].row.callFunc("takeFocus", {})
  end if
  paint()
end sub

sub onPick(e as object)
  rw = e.getRoSGNode()
  r = m.rows[Val(Mid(rw.id, 5))]
  c = r.cards[e.getData()]
  if c = invalid then return
  openCard(c)
end sub

sub openCard(c as object)
  if isTrue(c.demo) then
    scene().callFunc("push", {view: "SettingsView"})
  else if c.kind = "guide" then
    scene().callFunc("push", {view: "GuideView"})
  else if c.kind = "live" then
    list = m.live.callFunc("list", {cat: "@recent"})
    idx = -1
    for i = 0 to list.count() - 1
      if list[i].id = toStr(c.s.id) then idx = i
    end for
    ctx = "Recently watched"
    if idx < 0 then
      list = m.live.callFunc("list", {cat: "@fav"})
      ctx = "Favourites"
      idx = 0
      for i = 0 to list.count() - 1
        if list[i].id = toStr(c.s.id) then idx = i
      end for
    end if
    scene().callFunc("push", {view: "LivePlayer", list: list, index: idx, ctx: ctx})
  else if c.item <> invalid then
    openItem(c.item)
  end if
end sub

sub playCard(c as object)
  if c.item = invalid then
    openCard(c)
    return
  end if
  it = c.item
  typ = toStr(it.Type)
  if typ = "Movie" or typ = "Episode" then
    st = 0
    ppos = num(gv(gv(it, "UserData"), "PlaybackPositionTicks"))
    if ppos > 0 then st = Int(ppos / 10000000)
    scene().callFunc("push", {view: "VodPlayer", item: it, start: st})
  else
    openItem(it)
  end if
end sub

function onKeyEvent(key as string, press as boolean) as boolean
  if not press then return false
  if key = "down" then
    moveTo(m.cur + 1)
    return true
  else if key = "up" then
    if m.cur = 0 then return false
    moveTo(m.cur - 1)
    return true
  else if key = "back" then
    if m.cur > 0 then
      moveTo(0)
      return true
    end if
    return false
  end if
  if m.cur = 0 then
    if key = "left" then
      if m.slide > 0 then
        m.slide = m.slide - 1
        paint()
      end if
      return true
    else if key = "right" then
      if m.slide < m.slides.count() - 1 then
        m.slide = m.slide + 1
        paint()
      end if
      return true
    else if key = "OK" then
      openCard(m.slides[m.slide])
      return true
    else if key = "play" then
      playCard(m.slides[m.slide])
      return true
    end if
  else if key = "play" then
    c = curCard()
    if c <> invalid then playCard(c)
    return true
  end if
  return false
end function
