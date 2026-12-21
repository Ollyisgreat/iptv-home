' Jelly TV, guide layout (same as the Fire Stick):
' top half = the programme you're on, shown big; bottom half = a TV guide,
' channels down the left and two hours of programmes across, with a red line at the time now.
' ▲▼ changes channel (keeping the time), ◀▶ moves through programmes (the guide slides along),
' OK on what's on now tunes in part-way through; OK on anything else (or ✱) gives a menu.
function JT_SPAN() as integer
  return 7200
end function

function JT_W() as integer
  return 1410
end function

sub init()
  p = thm()
  m.p = p
  rect(m.top, 0, 0, 1920, 1080, p.bg1)
  ' picture of the programme you're on (top right), faded into the background
  m.bg = []
  for k = 0 to 1
    b = pic(m.top, 600, 0, 1320, 540, "scaleToZoom")
    b.loadWidth = 1320
    b.loadHeight = 540
    b.opacity = 0
    b.id = "b" + k.ToStr()
    b.observeField("loadStatus", "onBg")
    m.bg.push(b)
  end for
  m.bgi = 0
  m.bgKey = ""
  fd = pic(m.top, 600, 0, 1320, 540, "scaleToFill")
  fd.uri = "pkg:/images/jt_fade.png"
  fd.blendColor = p.bg1
  ' title · channel count · clock
  m.tt = lbl(m.top, 90, 46, "Jelly TV", 32, "b", p.text)
  m.sub = lbl(m.top, 90 + textW(m.tt) + 14, 53, "Tuning in…", 24, "r", p.muted, 700)
  m.clk = lbl(m.top, 1290, 44, jhm(nowSec()), 36, "s", p.text, 540)
  m.clk.horizAlign = "right"
  m.clk.opacity = 0.85
  ' the programme you're on
  m.nw = grp(m.top, 90, 112)
  m.nw.visible = false
  m.kick = grp(m.nw, 0, 0)
  m.tTitle = lbl(m.nw, 0, 0, "", 76, "b", p.text, 980)
  m.logo = pic(m.nw, 0, 0, 600, 124, "scaleToFit")
  m.logo.visible = false
  m.logo.observeField("loadStatus", "onLogo")
  m.tEp = lbl(m.nw, 0, 0, "", 29, "s", p.text, 980)
  m.tOv = lbl(m.nw, 0, 0, "", 21, "r", p.muted, 860)
  m.tOv.wrap = true
  m.tOv.maxLines = 2
  m.tOv.lineSpacing = 8
  m.timeG = grp(m.nw, 0, 0)
  m.tTime = lbl(m.timeG, 0, 0, "", 23, "r", p.muted)
  m.pBg = rbox(m.timeG, 0, 10, 280, 6, 3, "0x7F7F7F4D")
  m.pFill = rbox(m.timeG, 0, 10, 0, 6, 3, p.text)
  m.tLeft = lbl(m.timeG, 0, 0, "", 23, "r", p.muted)
  m.nxG = grp(m.nw, 0, 0)
  m.nxB = lbl(m.nxG, 0, 0, "Up next", 23, "s", p.text)
  m.nxT = lbl(m.nxG, textW(m.nxB) + 14, 0, "", 23, "r", p.muted, 880)
  ' hint · time ruler
  m.hint = lbl(m.top, 90, 556, "OK Watch  ·  ✱ More", 16, "r", p.muted)
  m.rul = grp(m.top, 420, 540)
  ' the guide
  m.clip = CreateObject("roSGNode", "Group")
  m.clip.clippingRect = [0, 592, 1920, 488]
  m.top.appendChild(m.clip)
  m.list = grp(m.clip, 90, 596)
  m.nowL = grp(m.top, 0, 540)
  rect(m.nowL, -1, 0, 3, 540, "0xFF3B4EFF")
  rbox(m.nowL, -8, 36, 17, 17, 8, "0xFF3B4EFF")
  m.nowL.visible = false
  m.msg = lbl(m.top, 90, 680, "", 25, "r", p.muted, 1740)
  m.msg.horizAlign = "center"
  m.msg.wrap = true
  m.ch = []
  m.rows = []
  m.r = 0
  m.bi = 0
  m.ft = nowSec()
  m.ws = ws0()
  m.ov = {}
  m.ovWant = ""
  m.seq = 0
  m.refT = mkTimer(60, "refresh", true)
  m.clkT = mkTimer(10, "clockTick", true)
  m.pvT = mkTimer(0.2, "loadExtras")
end sub

' half an hour before the last half-hour
function ws0() as integer
  n = nowSec()
  return n - (n mod 1800) - 1800
end function

function open(p as dynamic) as dynamic
  m.top.setFocus(true)
  m.jt = m.global.jtv
  m.jt.observeFieldScoped("resp", "onResp")
  m.refT.control = "start"
  m.clkT.control = "start"
  m.first = true
  askGrid()
  return invalid
end function

function onReturn(p as dynamic) as dynamic
  m.top.setFocus(true)
  askGrid()
  return invalid
end function

sub ask(q as object)
  m.seq = m.seq + 1
  q.tag = "jtv"
  q.seq = m.seq
  m.jt.req = q
end sub

sub askGrid()
  ask({op: "grid", ws: m.ws, span: JT_SPAN()})
end sub

sub refresh()
  ' keep the window moving with the clock when you're looking at "now"
  w0 = ws0()
  if m.ws < w0 then
    m.ws = w0
    if m.ft < w0 then m.ft = nowSec()
  end if
  askGrid()
end sub

sub clockTick()
  m.clk.text = jhm(nowSec())
  paintNowLine()
  paintTime()
end sub

' ---------- answers from the worker ----------
sub onResp(e as object)
  r = e.getData()
  if r = invalid then return
  if toStr(r.tag) <> "jtv" then return
  if r.op = "grid" then
    if not isTrue(r.ok) then
      if m.ch.count() = 0 then
        m.msg.text = "Couldn't load your library." + Chr(10) + toStr(r.err)
        m.sub.text = ""
      end if
      return
    end if
    if Int(num(r.ws)) <> m.ws then return
    m.ch = r.ch
    n = m.ch.count()
    if n = 0 then
      m.msg.text = "Nothing to put on yet. Add some films or shows to Jellyfin."
      return
    end if
    m.msg.text = ""
    s = "s"
    if n = 1 then s = ""
    m.sub.text = "· " + n.ToStr() + " channel" + s
    if m.first then
      m.first = false
      last = toStr(cfg().jtvLast)
      for i = 0 to n - 1
        if m.ch[i].name = last then m.r = i
      end for
    end if
    if m.r >= n then m.r = n - 1
    buildGrid()
  else if r.op = "tune" or r.op = "from" then
    if not isTrue(r.ok) then return
    c = cfg()
    c.jtvLast = r.name
    setCfg(c)
    scene().callFunc("push", {view: "VodPlayer", item: r.item, start: r.off, chan: {i: r.i, idx: r.idx, n: r.n, name: r.name, num: r.num}})
  end if
end sub

' ---------- the guide ----------
function xOf(t as integer) as integer
  return Int((t - m.gws) * JT_W() / JT_SPAN())
end function

' "2:55 PM" (no leading zero, like the Fire Stick guide)
function jhm(t as integer) as string
  s = hm(t)
  if Left(s, 1) = "0" then s = Mid(s, 2)
  return s
end function

sub buildGrid()
  p = m.p
  m.gws = m.ws
  ' ruler: every half hour
  m.rul.removeChildrenIndex(m.rul.getChildCount(), 0)
  t = m.ws
  while t < m.ws + JT_SPAN()
    lbl(m.rul, xOf(t), 10, jhm(t), 21, "s", p.muted)
    t = t + 1800
  end while
  m.list.removeChildrenIndex(m.list.getChildCount(), 0)
  m.rows = []
  now = nowSec()
  we = m.ws + JT_SPAN()
  for i = 0 to m.ch.count() - 1
    c = m.ch[i]
    g = grp(m.list, 0, i * 90)
    o = {g: g, blocks: []}
    o.cell = rbox(g, 0, 0, 320, 80, 16, "0x7F7F7F14")
    o.num = lbl(g, 18, 26, pad2(c.num), 21, "b", p.muted)
    chanLogo(g, c, 66, 16, 48)
    o.name = lbl(g, 130, 0, c.name, 23, "b", p.text, 176, 80)
    o.name.vertAlign = "center"
    bg = grp(g, 330, 0)
    for each q in c.p
      a = q.s
      b = q.e
      if a < m.ws then a = m.ws
      if b > we then b = we
      x = xOf(a)
      w = xOf(b) - x - 6
      if w > 4 then
        bl = {q: q, x: x, w: w}
        bl.g = grp(bg, x, 0)
        past = q.e <= now
        bl.past = past
        col = "0x7F7F7F1F"
        if past then col = "0x7F7F7F0F"
        bl.bg = rbox(bl.g, 0, 0, w, 80, 14, col)
        bl.ring = edge(bl.g, "ring20", -5, -5, w + 10, 90, "0xFFFFFFFF")
        bl.ring.visible = false
        px = 18
        if w < 60 then px = 6
        tw = w - px * 2
        if tw < 1 then tw = 1
        bl.t = lbl(bl.g, px, 12, q.n, 22, "b", p.text, tw)
        bl.s = lbl(bl.g, px, 42, joinDot([jhm(q.s), q.se]), 18, "r", p.muted, tw)
        if past then
          bl.t.opacity = 0.5
          bl.s.opacity = 0.5
        end if
        o.blocks.push(bl)
      end if
    end for
    m.rows.push(o)
  end for
  m.bi = blockAt(m.r, m.ft)
  paintGrid()
  paintNowLine()
end sub

' the block on row r that covers time t (or the nearest one)
function blockAt(r as integer, t as integer) as integer
  o = m.rows[r]
  if o = invalid then return 0
  best = 0
  for i = 0 to o.blocks.count() - 1
    q = o.blocks[i].q
    if q.s <= t and q.e > t then return i
    if q.s <= t then best = i
  end for
  return best
end function

sub chanLogo(parent as object, c as object, x as integer, y as integer, sz as integer)
  if toStr(c.logo) <> "" then
    lg = pic(parent, x, y, sz, sz, "scaleToFit")
    lg.loadWidth = 128
    lg.loadHeight = 128
    lg.uri = c.logo
    return
  end if
  rbox(parent, x, y, sz, sz, 12, toStr(c.col))
  ini = ""
  for each w in toStr(c.name).Split(" ")
    if w <> "" and Len(ini) < 2 then ini = ini + UCase(Left(w, 1))
  end for
  t = lbl(parent, x, y + Int(sz * 0.27), ini, Int(sz * 0.38), "b", "0xFFFFFFFF", sz)
  t.horizAlign = "center"
end sub

sub paintGrid()
  p = m.p
  for i = 0 to m.rows.count() - 1
    o = m.rows[i]
    sel = (i = m.r)
    if sel then o.cell.blendColor = "0x7F7F7F33" else o.cell.blendColor = "0x7F7F7F14"
    for j = 0 to o.blocks.count() - 1
      bl = o.blocks[j]
      f = sel and j = m.bi
      bl.ring.visible = f
      if f then
        bl.bg.blendColor = p.pill
        bl.t.color = p.pillText
        bl.s.color = p.pillText
        bl.t.opacity = 1
        bl.s.opacity = 0.6
      else
        if bl.past then bl.bg.blendColor = "0x7F7F7F0F" else bl.bg.blendColor = "0x7F7F7F1F"
        bl.t.color = p.text
        bl.s.color = p.muted
        if bl.past then
          bl.t.opacity = 0.5
          bl.s.opacity = 0.5
        else
          bl.t.opacity = 1
          bl.s.opacity = 1
        end if
      end if
    end for
  end for
  ' keep the row you're on in view (two rows above it)
  top = m.r - 2
  if top < 0 then top = 0
  tween(m.list, "translation", [90, 596 - top * 90], 0.2)
  paintPreview()
end sub

sub paintNowLine()
  n = nowSec()
  if m.gws = invalid or m.rows.count() = 0 then
    m.nowL.visible = false
    return
  end if
  if n < m.gws or n > m.gws + JT_SPAN() then
    m.nowL.visible = false
    return
  end if
  m.nowL.visible = true
  m.nowL.translation = [420 + xOf(n), 540]
end sub

function curProg() as dynamic
  o = m.rows[m.r]
  if o = invalid then return invalid
  bl = o.blocks[m.bi]
  if bl = invalid then return invalid
  return bl.q
end function

' ---------- the programme you're on ----------
sub paintPreview()
  q = curProg()
  if q = invalid then return
  p = m.p
  c = m.ch[m.r]
  m.nw.visible = true
  ' LIVE / LATER / EARLIER · logo · 01 · WWE
  now = nowSec()
  m.kick.removeChildrenIndex(m.kick.getChildCount(), 0)
  tag = "LIVE"
  tcol = "0xFF3B4EFF"
  tfg = "0xFFFFFFFF"
  if q.s > now then
    tag = "LATER"
    tcol = "0x7F7F7F47"
    tfg = p.text
  else if q.e <= now then
    tag = "EARLIER"
    tcol = "0x7F7F7F47"
    tfg = p.text
  end if
  tl = lbl(invalid, 11, 10, tag, 18, "b", tfg)
  tw = textW(tl) + 22
  rbox(m.kick, 0, 7, tw, 32, 8, tcol)
  m.kick.appendChild(tl)
  chanLogo(m.kick, c, tw + 14, 0, 46)
  lbl(m.kick, tw + 74, 9, pad2(c.num) + " · " + UCase(c.name), 22, "b", p.accent, 800)
  key = toStr(q.id) + "@" + q.s.ToStr()
  if key <> m.pvKey then
    m.pvKey = key
    m.tTitle.text = q.n
    m.tTitle.visible = true
    m.logo.visible = false
    m.logoOn = false
    m.tEp.text = q.ep
    m.tOv.text = ""
    m.ovWant = toStr(q.id)
    if m.ov[m.ovWant] <> invalid then m.tOv.text = m.ov[m.ovWant]
    ' up next on this channel
    m.nxT.text = ""
    for each x in c.p
      if x.s >= q.e and m.nxT.text = "" then m.nxT.text = jhm(x.s) + " · " + x.n + iif(x.se <> "", " · " + x.se, "")
    end for
    m.nxG.visible = m.nxT.text <> ""
    restart(m.pvT)
  end if
  m.cur = q
  paintTime()
  stackPreview()
end sub

function iif(c as boolean, a as dynamic, b as dynamic) as dynamic
  if c then return a
  return b
end function

' logo, overview and picture load once you stop moving
sub loadExtras()
  q = m.cur
  if q = invalid then return
  m.logoFor = toStr(q.sid)
  m.logo.uri = jfImg(q.sid, "Logo", 640)
  if m.ov[toStr(q.id)] = invalid then jf("ov", "/Users/" + acct().uid + "/Items/" + toStr(q.id))
  backdrop(q)
end sub

sub stackPreview()
  y = 64
  if m.logoOn then
    m.logo.translation = [0, y]
    y = y + Int(m.logo.height)
  else
    m.tTitle.translation = [0, y - 4]
    y = y + 80
  end if
  y = y + 14
  m.tEp.translation = [0, y]
  y = y + 38
  if m.tOv.text <> "" then
    m.tOv.translation = [0, y + 8]
    y = y + 8 + Int(m.tOv.boundingRect().height)
  end if
  m.timeG.translation = [0, y + 16]
  y = y + 16 + 30
  m.nxG.translation = [0, y + 8]
end sub

sub paintTime()
  q = m.cur
  if q = invalid then return
  m.tTime.text = jhm(q.s) + " – " + jhm(q.e)
  w = textW(m.tTime)
  now = nowSec()
  live = q.s <= now and q.e > now
  m.pBg.visible = live
  m.pFill.visible = live
  x = w + 20
  if live then
    m.pBg.translation = [x, 10]
    m.pFill.translation = [x, 10]
    f = (now - q.s) / (q.e - q.s)
    m.pFill.width = Int(280 * f)
    x = x + 300
    rest = q.e - now
    if rest < 60 then rest = 60
    m.tLeft.text = dur(rest) + " left"
  else if q.s > now then
    m.tLeft.text = "Starts in " + dur(q.s - now)
  else
    m.tLeft.text = dur(q.e - q.s)
  end if
  m.tLeft.translation = [x, 0]
end sub

sub onApi(e as object)
  if not apiFresh(e) then return
  r = e.getData()
  if r.kind = "ov" then
    t = toStr(gv(r.data, "Overview"))
    id = toStr(gv(r.data, "Id"))
    if id <> "" then m.ov[id] = t
    if id = m.ovWant then
      m.tOv.text = t
      stackPreview()
    end if
  end if
end sub

sub backdrop(q as object)
  k = toStr(q.sid)
  if k = m.bgKey then return
  m.bgKey = k
  m.bgAlt = ""
  if not isTrue(q.movie) then m.bgAlt = jfImg(q.id, "Primary", 1280)
  m.bgi = 1 - m.bgi
  nb = m.bg[m.bgi]
  nb.opacity = 0
  nb.uri = jfImg(k, "Backdrop", 1280)
end sub

sub onBg(e as object)
  po = e.getRoSGNode()
  st = e.getData()
  i = Val(Mid(po.id, 2))
  if i <> m.bgi then return
  if st = "ready" then
    tween(po, "opacity", 1.0, 0.5)
    tween(m.bg[1 - i], "opacity", 0.0, 0.5)
  else if st = "failed" then
    if m.bgAlt <> "" then
      u = m.bgAlt
      m.bgAlt = ""
      po.uri = u
    else
      tween(m.bg[1 - i], "opacity", 0.0, 0.3)
    end if
  end if
end sub

sub onLogo()
  st = m.logo.loadStatus
  if st = "ready" then
    if m.cur = invalid then return
    if toStr(m.cur.sid) <> m.logoFor then return
    bw = m.logo.bitmapWidth
    bh = m.logo.bitmapHeight
    if bw > 0 and bh > 0 then
      sc = 600 / bw
      if 124 / bh < sc then sc = 124 / bh
      m.logo.width = Int(bw * sc)
      m.logo.height = Int(bh * sc)
      m.logo.visible = true
      m.tTitle.visible = false
      m.logoOn = true
      stackPreview()
    end if
  else if st = "failed" then
    m.logo.visible = false
    m.tTitle.visible = true
    m.logoOn = false
    stackPreview()
  end if
end sub

' ---------- moving around ----------
sub moveRow(d as integer)
  n = m.rows.count()
  if n = 0 then return
  r = m.r + d
  if r < 0 then r = 0
  if r > n - 1 then r = n - 1
  if r = m.r then return
  m.r = r
  m.bi = blockAt(r, m.ft)
  paintGrid()
end sub

sub moveBlock(d as integer)
  o = m.rows[m.r]
  if o = invalid then return
  j = m.bi + d
  if j >= 0 and j < o.blocks.count() then
    q = o.blocks[j].q
    ' the next programme starts off the right-hand edge: slide the guide along half an hour
    if d > 0 and q.s >= m.ws + JT_SPAN() - 1800 and m.ws < ws0() + 86400 then
      m.ft = q.s
      shiftWindow(1800)
      return
    end if
    m.bi = j
    m.ft = q.s
    if q.s < m.ws then m.ft = m.ws
    paintGrid()
    return
  end if
  if d > 0 and m.ws < ws0() + 86400 then
    m.ft = m.ws + JT_SPAN()
    shiftWindow(1800)
  else if d < 0 and m.ws > ws0() then
    m.ft = m.ws - 1
    shiftWindow(-1800)
  end if
end sub

sub shiftWindow(d as integer)
  m.ws = m.ws + d
  if m.ws < ws0() then m.ws = ws0()
  askGrid()
end sub

' OK: tune in if it's on now, otherwise a menu
sub pick(menuAlways as boolean)
  q = curProg()
  if q = invalid then return
  now = nowSec()
  live = q.s <= now and q.e > now
  if live and not menuAlways then
    ask({op: "tune", i: m.r})
    return
  end if
  m.menuQ = q
  items = []
  if live then items.push({label: "Watch live"})
  items.push({label: "Watch from the start"})
  if isTrue(q.movie) then items.push({label: "View film"}) else items.push({label: "View show"})
  if not live then items.push({label: "Watch this channel now"})
  m.menuItems = items
  mn = scene().callFunc("push", {view: "SideMenu", title: q.n, items: items})
  mn.observeField("chosen", "onMenu")
end sub

sub onMenu(e as object)
  i = e.getData()
  if i < 0 then return
  l = m.menuItems[i].label
  q = m.menuQ
  if l = "Watch live" or l = "Watch this channel now" then
    ask({op: "tune", i: m.r})
  else if l = "Watch from the start" then
    ask({op: "from", i: m.r, idx: q.idx})
  else if l = "View film" then
    openItem({Id: q.sid, Type: "Movie"})
  else if l = "View show" then
    openItem({Id: q.sid, Type: "Series"})
  end if
end sub

sub leave()
  m.refT.control = "stop"
  m.clkT.control = "stop"
  m.jt.unobserveFieldScoped("resp")
  scene().callFunc("pop", {})
end sub

function onKeyEvent(key as string, press as boolean) as boolean
  if not press then return true
  if key = "back" then
    ' back to "now" first, then out
    if m.ws <> ws0() then
      m.ws = ws0()
      m.ft = nowSec()
      askGrid()
    else
      leave()
    end if
    return true
  end if
  if m.rows.count() = 0 then return true
  if key = "up" then
    moveRow(-1)
  else if key = "down" then
    moveRow(1)
  else if key = "rewind" then
    moveRow(-5)
  else if key = "fastforward" then
    moveRow(5)
  else if key = "left" then
    moveBlock(-1)
  else if key = "right" then
    moveBlock(1)
  else if key = "OK" or key = "play" then
    pick(false)
  else if key = "options" then
    pick(true)
  end if
  return true
end function
