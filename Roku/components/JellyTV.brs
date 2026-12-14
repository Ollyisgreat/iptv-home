' Jelly TV screen: channels on the left, what's on now on the right (picture, title, time left,
' View show / Watch from start, then Up next). OK tunes in part-way through, like real TV.
sub init()
  p = thm()
  m.p = p
  m.glass = isTrue(p.glassTheme)
  rect(m.top, 0, 0, 1920, 1080, p.bg1)
  if not m.glass and toStr(p.stage) <> "" and not isTrue(p.mid) then
    st = pic(m.top, 0, 0, 1920, 1080, "scaleToFill")
    st.uri = p.stage
  end if
  if isTrue(p.mid) then
    gl = pic(m.top, 0, 0, 1920, 1080, "scaleToFill")
    gl.uri = "pkg:/images/wfade_v.png"
    gl.blendColor = "0x1D2A5566"
    gl.scaleRotateCenter = [960, 540]
    gl.rotation = 3.14159
  end if
  bx = 538
  bw = 1382
  if m.glass then
    bx = 0
    bw = 1920
  end if
  m.bg = []
  for k = 0 to 1
    b = pic(m.top, bx, 0, bw, 1080, "scaleToZoom")
    b.loadWidth = 1280
    b.loadHeight = 720
    b.opacity = 0
    b.id = "b" + k.ToStr()
    b.observeField("loadStatus", "onBg")
    m.bg.push(b)
  end for
  m.bgi = 0
  m.bgKey = ""
  if m.glass then
    s1 = pic(m.top, 0, 0, 1300, 1080, "scaleToFill")
    s1.uri = "pkg:/images/grad_left.png"
    s2 = pic(m.top, 0, 420, 1920, 660, "scaleToFill")
    s2.uri = "pkg:/images/grad_up.png"
    s3 = pic(m.top, 0, 0, 1920, 240, "scaleToFill")
    s3.uri = "pkg:/images/grad_down.png"
  else
    f1 = pic(m.top, bx, 0, 760, 1080, "scaleToFill")
    f1.uri = "pkg:/images/wfade_h.png"
    f1.blendColor = p.bg1
    f2 = pic(m.top, bx, 340, bw, 740, "scaleToFill")
    f2.uri = "pkg:/images/wfade_v.png"
    f2.blendColor = p.bg1
    f3 = pic(m.top, bx, 0, bw, 260, "scaleToFill")
    f3.uri = "pkg:/images/wfade_v.png"
    f3.blendColor = p.bg1
    f3.scaleRotateCenter = [bw / 2, 130]
    f3.rotation = 3.14159
  end if
  ' title + clock
  ttl = "Jelly TV"
  if m.glass then ttl = "J E L L Y   T V"
  m.tt = lbl(m.top, 90, 46, ttl, 58, "b", p.text)
  m.sub = lbl(m.top, 92, 124, "Tuning in to your library…", 22, "r", p.muted, 600)
  m.clk = lbl(m.top, 1290, 52, hm(), 36, "s", p.muted, 540)
  m.clk.horizAlign = "right"
  ' channel list
  m.lx = 62
  m.ly = 184
  m.lw = 680
  m.lh = 820
  if m.glass then
    rbox(m.top, 44, 170, 700, 866, 40, "0x78828C40")
    edge(m.top, "thin40", 44, 170, 700, 866, "0xFFFFFF38")
    m.lx = 58
    m.ly = 190
    m.lh = 826
  end if
  m.clip = CreateObject("roSGNode", "Group")
  m.clip.clippingRect = [m.lx - 10, m.ly - 6, m.lw + 20, m.lh + 12]
  m.top.appendChild(m.clip)
  m.list = grp(m.clip, m.lx, m.ly)
  m.msg = lbl(m.top, m.lx + 20, m.ly + 60, "", 25, "r", p.muted, m.lw - 40)
  m.msg.wrap = true
  m.rows = []
  m.ch = []
  m.sel = 0
  m.scroll = 0
  m.zone = "list"
  m.bi = 0
  ' preview
  px = 800
  if m.glass then px = 790
  m.pv = grp(m.top, px, 0)
  m.pv.visible = false
  rbox(m.pv, 0, 516, 86, 36, 8, "0xFF3B30FF")
  lv = lbl(m.pv, 0, 521, "LIVE", 19, "b", "0xFFFFFFFF", 86)
  lv.horizAlign = "center"
  kc = p.accent
  if m.glass then kc = "0xFFFFFFFF"
  m.kickG = grp(m.pv, 100, 515)
  m.kick = lbl(m.pv, 150, 522, "", 20, "b", kc, 860)
  m.tTitle = lbl(m.pv, 0, 562, "", 70, "b", p.text, 1030)
  m.logo = pic(m.pv, 0, 556, 600, 100, "scaleToFit")
  m.logo.visible = false
  m.logo.observeField("loadStatus", "onLogo")
  m.tEp = lbl(m.pv, 0, 660, "", 27, "s", p.text, 1030)
  m.tOv = lbl(m.pv, 0, 704, "", 22, "r", p.muted, 960)
  m.tOv.wrap = true
  m.tOv.maxLines = 2
  m.tTime = lbl(m.pv, 0, 776, "", 22, "r", p.muted)
  m.pBg = rect(m.pv, 0, 786, 300, 6, p.bar)
  m.pFill = rect(m.pv, 0, 786, 0, 6, p.accent)
  if m.glass then
    m.pBg.color = "0xFFFFFF40"
    m.pFill.color = "0xFFFFFFFF"
  end if
  m.tLeft = lbl(m.pv, 0, 776, "", 22, "r", p.muted)
  m.btns = []
  bx2 = 0
  for each d in [{k: "view", t: "View show"}, {k: "start", t: "Watch from start", ic: "restart"}]
    g = grp(m.pv, bx2, 822)
    o = {k: d.k, g: g}
    o.bg = rbox(g, 0, 0, 10, 60, 29, p.glass)
    o.ed = edge(g, "thin29", 0, 0, 10, 60, p.glassB)
    lx = 30
    if d.ic <> invalid then
      o.ic = icon(g, d.ic, 26, 18, 24, p.text)
      lx = 60
    end if
    o.l = lbl(g, lx, 14, d.t, 23, "s", p.text)
    o.lx = lx
    m.btns.push(o)
    bx2 = bx2 + 260
  end for
  m.nx = []
  for j = 0 to 2
    g = grp(m.pv, j * 344, 908)
    rbox(g, 0, 0, 328, 112, 20, p.glass)
    edge(g, "thin24", 0, 0, 328, 112, p.glassB)
    o = {g: g}
    o.t = lbl(g, 22, 16, "", 18, "b", p.muted, 290)
    o.n = lbl(g, 22, 42, "", 22, "s", p.text, 290)
    o.e = lbl(g, 22, 72, "", 18, "r", p.muted, 290)
    m.nx.push(o)
  end for
  m.slots = invalid
  m.ov = {}
  m.ovId = ""
  m.refT = mkTimer(20, "refresh", true)
  m.pvT = mkTimer(0.15, "askSlots")
  m.clkT = mkTimer(10, "clockTick", true)
  m.seq = 0
  layoutBtns()
end sub

function open(p as dynamic) as dynamic
  m.top.setFocus(true)
  m.jt = m.global.jtv
  m.jt.observeFieldScoped("resp", "onResp")
  m.refT.control = "start"
  m.clkT.control = "start"
  ask({op: "list"})
  return invalid
end function

function onReturn(p as dynamic) as dynamic
  m.top.setFocus(true)
  ask({op: "list"})
  return invalid
end function

sub ask(q as object)
  m.seq = m.seq + 1
  q.tag = "jtv"
  q.seq = m.seq
  m.jt.req = q
end sub

sub refresh()
  ask({op: "list"})
end sub

sub clockTick()
  m.clk.text = hm()
  paintTime()
end sub

' ---------- answers from the worker ----------
sub onResp(e as object)
  r = e.getData()
  if r = invalid then return
  if toStr(r.tag) <> "jtv" then return
  if r.op = "list" then
    if not isTrue(r.ok) then
      if m.ch.count() = 0 then
        m.msg.text = "Couldn't load your library." + Chr(10) + toStr(r.err)
        m.sub.text = "Jelly TV"
      end if
      return
    end if
    first = (m.ch.count() = 0)
    m.ch = r.ch
    if m.ch.count() = 0 then
      m.msg.text = "Nothing to put on yet. Add some films or shows to Jellyfin."
      return
    end if
    m.msg.text = ""
    n = m.ch.count()
    s = "s"
    if n = 1 then s = ""
    m.sub.text = n.ToStr() + " channel" + s + " · from your library"
    if first or m.rows.count() <> n then
      if first then
        last = toStr(cfg().jtvLast)
        for i = 0 to n - 1
          if m.ch[i].name = last then m.sel = i
        end for
      end if
      if m.sel >= n then m.sel = 0
      buildRows()
    else
      for i = 0 to n - 1
        fillRow(i)
      end for
    end if
    askSlots()
  else if r.op = "slots" then
    if Int(num(r.i)) <> m.sel then return
    m.slots = r.slots
    paintPreview()
  else if r.op = "tune" then
    if not isTrue(r.ok) then return
    c = cfg()
    c.jtvLast = r.name
    setCfg(c)
    scene().callFunc("push", {view: "VodPlayer", item: r.item, start: r.off, chan: {i: r.i, idx: r.idx, n: r.n, name: r.name, num: r.num}})
  end if
end sub

' ---------- channel list ----------
sub buildRows()
  m.list.removeChildrenIndex(m.list.getChildCount(), 0)
  m.rows = []
  p = m.p
  for i = 0 to m.ch.count() - 1
    g = grp(m.list, 0, i * 106)
    o = {g: g}
    o.bg = rbox(g, 0, 0, m.lw - 10, 100, 22, p.pill)
    o.bg.visible = false
    o.num = lbl(g, 22, 36, pad2(m.ch[i].num), 22, "s", p.muted)
    chanLogo(g, m.ch[i], 76, 21, 58)
    o.name = lbl(g, 152, 14, m.ch[i].name, 28, "s", p.text, m.lw - 190)
    o.now = lbl(g, 152, 50, "", 20, "r", p.muted, m.lw - 190)
    o.barBg = rect(g, 152, 82, 380, 4, p.bar)
    o.bar = rect(g, 152, 82, 0, 4, p.accent)
    m.rows.push(o)
    fillRow(i)
  end for
  paintRows()
  scrollTo(false)
end sub

' the channel's own little logo, or its initials on its colour
sub chanLogo(parent as object, c as object, x as integer, y as integer, sz as integer)
  if toStr(c.logo) <> "" then
    lg = pic(parent, x, y, sz, sz, "scaleToFit")
    lg.loadWidth = 128
    lg.loadHeight = 128
    lg.uri = c.logo
    return
  end if
  r = 14
  if sz < 50 then r = 9
  rbox(parent, x, y, sz, sz, r, toStr(c.col))
  ini = ""
  for each w in toStr(c.name).Split(" ")
    if w <> "" and Len(ini) < 2 then ini = ini + UCase(Left(w, 1))
  end for
  t = lbl(parent, x, y + Int(sz * 0.27), ini, Int(sz * 0.38), "b", "0xFFFFFFFF", sz)
  t.horizAlign = "center"
end sub

sub fillRow(i as integer)
  o = m.rows[i]
  c = m.ch[i]
  if o = invalid or c = invalid then return
  o.now.text = toStr(c.now.line)
  o.bar.width = Int(380 * frac(c.now))
end sub

function frac(s as dynamic) as float
  if s = invalid then return 0
  a = Int(num(s.s))
  b = Int(num(s.e))
  if b <= a then return 0
  v = (nowSec() - a) / (b - a)
  if v < 0 then v = 0
  if v > 1 then v = 1
  return v
end function

sub paintRows()
  p = m.p
  for i = 0 to m.rows.count() - 1
    o = m.rows[i]
    f = (i = m.sel)
    o.bg.visible = f and m.zone = "list"
    hi = f and m.zone = "list"
    if hi then
      o.name.color = p.pillText
      o.num.color = p.focusMuted
      o.now.color = p.focusMuted
    else
      o.name.color = p.text
      o.num.color = p.muted
      o.now.color = p.muted
      if f then o.name.color = p.accent
    end if
  end for
end sub

sub scrollTo(anim as boolean)
  y = m.sel * 106
  if y - m.scroll > m.lh - 106 then m.scroll = y - (m.lh - 106)
  if y < m.scroll then m.scroll = y
  if m.scroll < 0 then m.scroll = 0
  if anim then
    tween(m.list, "translation", [m.lx, m.ly - m.scroll], 0.2)
  else
    m.list.translation = [m.lx, m.ly - m.scroll]
  end if
end sub

sub moveSel(d as integer)
  n = m.ch.count()
  if n = 0 then return
  i = m.sel + d
  if i < 0 then i = 0
  if i > n - 1 then i = n - 1
  if i = m.sel then return
  m.sel = i
  paintRows()
  scrollTo(true)
  ' show the basics straight away, the rest when you stop moving
  m.slots = [m.ch[i].now]
  paintPreview()
  restart(m.pvT)
end sub

sub askSlots()
  if m.ch.count() = 0 then return
  ask({op: "slots", i: m.sel})
end sub

' ---------- preview ----------
sub paintPreview()
  if m.slots = invalid or m.ch.count() = 0 then return
  if m.slots.count() = 0 then return
  s = m.slots[0]
  c = m.ch[m.sel]
  m.pv.visible = true
  m.kick.text = pad2(c.num) + " · " + UCase(c.name)
  if m.kickFor <> c.name then
    m.kickFor = c.name
    m.kickG.removeChildrenIndex(m.kickG.getChildCount(), 0)
    chanLogo(m.kickG, c, 0, 0, 38)
  end if
  if m.cur = invalid or toStr(m.cur.id) <> toStr(s.id) then
    m.tTitle.text = toStr(s.title)
    m.tTitle.visible = true
    m.logo.visible = false
    m.logoFor = toStr(s.sid)
    m.logo.uri = jfImg(s.sid, "Logo", 640)
    m.tEp.text = toStr(s.ep)
    m.tOv.text = ""
    m.ovWant = toStr(s.id)
    if m.ov[m.ovWant] <> invalid then
      m.tOv.text = m.ov[m.ovWant]
    else
      jf("ov", "/Users/" + acct().uid + "/Items/" + m.ovWant)
    end if
    backdrop(s)
    if isTrue(s.movie) then m.btns[0].l.text = "View film" else m.btns[0].l.text = "View show"
    layoutBtns()
  end if
  m.cur = s
  paintTime()
  for j = 0 to 2
    o = m.nx[j]
    n = m.slots[j + 1]
    o.g.visible = (n <> invalid)
    if n <> invalid then
      o.t.text = hm(Int(num(n.s)))
      o.n.text = toStr(n.title)
      o.e.text = toStr(n.ep)
    end if
  end for
end sub

sub paintTime()
  s = m.cur
  if s = invalid then return
  a = Int(num(s.s))
  b = Int(num(s.e))
  m.tTime.text = hm(a) + " – " + hm(b)
  w = textW(m.tTime)
  m.pBg.translation = [w + 22, 786]
  m.pFill.translation = [w + 22, 786]
  m.pFill.width = Int(300 * frac(s))
  left = b - nowSec()
  if left < 60 then left = 60
  m.tLeft.text = dur(left) + " left"
  m.tLeft.translation = [w + 344, 776]
end sub

sub onApi(e as object)
  if not apiFresh(e) then return
  r = e.getData()
  if r.kind = "ov" then
    t = toStr(gv(r.data, "Overview"))
    id = toStr(gv(r.data, "Id"))
    if id <> "" then m.ov[id] = t
    if id = m.ovWant then m.tOv.text = t
  end if
end sub

sub backdrop(s as object)
  k = toStr(s.sid)
  if k = m.bgKey then return
  m.bgKey = k
  m.bgAlt = ""
  if not isTrue(s.movie) then m.bgAlt = jfImg(s.id, "Primary", 1280)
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
    tween(po, "opacity", 1.0, 0.45)
    tween(m.bg[1 - i], "opacity", 0.0, 0.45)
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
    bw = m.logo.bitmapWidth
    bh = m.logo.bitmapHeight
    if bw > 0 and bh > 0 then
      sc = 600 / bw
      if 100 / bh < sc then sc = 100 / bh
      m.logo.width = Int(bw * sc)
      m.logo.height = Int(bh * sc)
      m.logo.translation = [0, 656 - Int(bh * sc)]
      m.logo.visible = true
      m.tTitle.visible = false
    end if
  else if st = "failed" then
    m.logo.visible = false
    m.tTitle.visible = true
  end if
end sub

sub layoutBtns()
  p = m.p
  x = 0
  for i = 0 to m.btns.count() - 1
    o = m.btns[i]
    w = o.lx + textW(o.l) + 30
    o.bg.width = w
    o.ed.width = w
    o.g.translation = [x, 822]
    o.g.scaleRotateCenter = [w / 2, 30]
    x = x + w + 16
    f = (m.zone = "btns" and m.bi = i)
    if f then
      o.bg.blendColor = p.pill
      o.l.color = p.pillText
      o.ed.visible = false
      tween(o.g, "scale", [1.06, 1.06], 0.15)
    else
      o.bg.blendColor = p.glass
      o.l.color = p.text
      o.ed.visible = true
      tween(o.g, "scale", [1.0, 1.0], 0.15)
    end if
    if o.ic <> invalid then o.ic.blendColor = o.l.color
  end for
end sub

sub btnAction(k as string)
  s = m.cur
  if s = invalid then return
  if k = "view" then
    if isTrue(s.movie) then openItem({Id: s.sid, Type: "Movie"}) else openItem({Id: s.sid, Type: "Series"})
  else if k = "start" then
    scene().callFunc("push", {view: "VodPlayer", item: s.item, start: 0})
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
    if m.zone = "btns" then
      m.zone = "list"
      paintRows()
      layoutBtns()
    else
      leave()
    end if
    return true
  end if
  if m.ch.count() = 0 then return true
  if m.zone = "list" then
    if key = "up" then
      moveSel(-1)
    else if key = "down" then
      moveSel(1)
    else if key = "rewind" then
      moveSel(-5)
    else if key = "fastforward" then
      moveSel(5)
    else if key = "right" then
      if m.cur <> invalid then
        m.zone = "btns"
        m.bi = 0
        paintRows()
        layoutBtns()
      end if
    else if key = "OK" or key = "play" then
      ask({op: "tune", i: m.sel})
    end if
  else
    if key = "left" then
      if m.bi > 0 then
        m.bi = m.bi - 1
      else
        m.zone = "list"
        paintRows()
      end if
      layoutBtns()
    else if key = "right" then
      if m.bi < m.btns.count() - 1 then m.bi = m.bi + 1
      layoutBtns()
    else if key = "OK" then
      btnAction(m.btns[m.bi].k)
    end if
  end if
  return true
end function
