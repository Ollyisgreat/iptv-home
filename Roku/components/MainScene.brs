sub init()
  c = loadCfg()
  th = toStr(c.theme)
  if th <> "light" and th <> "dark" and th <> "glass" then th = "midnight"
  ' the Midnight look froze on an earlier launch: use the classic look and say where
  sec = CreateObject("roRegistrySection", "tvhome")
  m.froze = ""
  if th = "midnight" and sec.Exists("midBoot2") then
    m.froze = sec.Read("midBoot2")
    th = "dark"
  end if
  v = CreateObject("roSGNode", "Video")
  v.width = 1920
  v.height = 1080
  v.enableUI = false
  v.visible = false
  v.notificationInterval = 1
  live = CreateObject("roSGNode", "LiveData")
  vbg = CreateObject("roSGNode", "Rectangle")
  vbg.color = "0x000000FF"
  vbg.visible = false
  m.global.addFields({cfg: c, devId: CreateObject("roDeviceInfo").GetChannelClientId(), theme: th, alt: {}, imgv: "", vid: v, live: live, playingId: "", guideCat: "", vbg: vbg, epgCache: {}, bootErr: ""})
  ' start the Jelly TV worker only once the settings it reads are there
  jt = CreateObject("roSGNode", "JtvTask")
  m.global.addFields({jtv: jt})
  jt.control = "RUN"
  m.top.backgroundURI = ""
  m.stack = []
  m.curTab = "explore"
  m.ui = invalid
  m.top.appendChild(vbg)
  m.top.appendChild(v)
  ' the header (tabs + buttons) takes focus through this node; its keys bubble up to the scene
  m.hdrF = CreateObject("roSGNode", "Group")
  m.hdrF.focusable = true
  m.top.appendChild(m.hdrF)
  m.layer = grp(m.top)
  m.toastG = grp(m.top)
  m.toastT = mkTimer(2.6, "hideToast")
  m.clockT = mkTimer(10, "tick", true)
  m.clockT.control = "start"
  m.global.observeField("theme", "onTheme")
  m.exitAt = -100000
  m.conn = ""
  m.cnt = invalid
  mark("start")
  safeStart()
  m.bootT = mkTimer(4, "bootOk")
  m.bootT.control = "start"
  if m.froze <> "" then showErr("The new look froze last time at '" + m.froze + "', so TV Home opened in the classic look. Send this to Claude.")
  mark("channels")
  live.callFunc("load", {})
  mark("sign in")
  if not jfOn() then autoSignIn()
  mark("init done (first frame)")
end sub

' if the Midnight look fails to start on this Roku, open in the classic look and say why on screen
sub safeStart()
  try
    build()
  catch e
    m.global.bootErr = m.global.bootErr + " / Start: " + errText(e)
  end try
  if m.global.bootErr = "" then return
  err = m.global.bootErr
  print "TV Home start error: "; err
  m.global.unobserveField("theme")
  m.global.theme = "dark"
  m.global.bootErr = ""
  try
    build()
  catch e2
    err = err + " / classic: " + errText(e2)
  end try
  m.global.observeField("theme", "onTheme")
  showErr("Error (send this to Claude): " + err)
end sub

' the first screen has been up for a few seconds: this launch didn't freeze
sub bootOk()
  if m.global.theme <> "midnight" then return
  sec = CreateObject("roRegistrySection", "tvhome")
  sec.Delete("midBoot2")
  sec.Flush()
end sub

sub showErr(err as string)
  m.errL = lbl(m.top, 60, 990, err, 22, "r", "0xFF6B6BFF", 1800)
  m.errL.wrap = true
  m.errL.maxLines = 3
  m.errT = mkTimer(60, "hideErr")
  m.errT.control = "start"
end sub

sub hideErr()
  if m.errL <> invalid then m.errL.visible = false
end sub

' the built-in Jellyfin account (signed in automatically on first launch)
function DEF_JF() as object
  return {server: "https://ollyisgreat.eros.bysh.me/jellyfin", user: "ollyisgreat", pw: "12345"}
end function

function loadCfg() as object
  sec = CreateObject("roRegistrySection", "tvhome")
  c = invalid
  if sec.Exists("cfg") then c = ParseJson(sec.Read("cfg"))
  if c = invalid then c = {}
  d = {jfServer: DEF_JF().server, jfUser: DEF_JF().user, jfToken: "", jfUid: "", ipServer: "http://cf.2connectcdn.live", ipUser: "753d956d2244", ipPass: "8942b01377", ipFmt: "m3u8", favs: [], recents: [], theme: "midnight"}
  for each k in d
    if c[k] = invalid then c[k] = d[k]
  end for
  ' not signed in yet: use the built-in accounts
  if toStr(c.jfToken) = "" then
    c.jfServer = d.jfServer
    c.jfUser = d.jfUser
  end if
  ' the Roku now matches the Fire Stick, which uses the Midnight look
  if not isTrue(c.midDefault) then
    c.theme = "midnight"
    c.midDefault = true
    sec.Write("cfg", FormatJson(c))
    sec.Flush()
  end if
  if toStr(c.ipServer) = "" or toStr(c.ipUser) = "" then
    c.ipServer = d.ipServer
    c.ipUser = d.ipUser
    c.ipPass = d.ipPass
  end if
  return c
end function

' ---------- build the home screen (rebuilt when the theme changes) ----------
sub build()
  m.pal = invalid
  p = thm()
  m.top.backgroundColor = p.bg1
  if m.ui <> invalid then m.top.removeChild(m.ui)
  m.ui = CreateObject("roSGNode", "Group")
  m.top.insertChild(m.ui, 0)
  bgp = pic(m.ui, 0, 0, 1920, 1080, "scaleToFill")
  bgp.uri = p.stage
  if isTrue(p.mid) then bgp.uri = "pkg:/images/stage_mid.png"
  m.amb = pic(m.ui, -80, -80, 2080, 1240, "scaleToFill")
  m.amb.loadWidth = 48
  m.amb.loadHeight = 27
  m.amb.opacity = 0
  m.pages = {}
  m.pageG = grp(m.ui)
  mark("pages")
  for each k in PAGE_IDS()
    mark("making " + k)
    if k = "explore" and isTrue(p.mid) then
      pg = CreateObject("roSGNode", "MidHome")
    else if k = "explore" then
      pg = CreateObject("roSGNode", "ExplorePage")
    else if k = "football" or k = "wrestling" then
      pg = CreateObject("roSGNode", pageComp(k))
    else
      pg = CreateObject("roSGNode", "LibPage")
      pg.section = k
    end if
    mark("made " + k)
    pg.visible = false
    ' the Midnight top bar is shorter, so the other pages sit higher
    if isTrue(p.mid) and k <> "explore" then pg.translation = [-30, -104]
    m.pageG.appendChild(pg)
    m.pages[k] = pg
  end for
  mark("top bar")
  buildHeader()
  mark("home page")
  m.hz = "tabs"
  m.hi = 0
  mark("show home")
  showPage(m.curTab, false)
  mark("focus")
  focusHeader("tabs", tabIndex(m.curTab))
  mark("built")
end sub

' the pages that live under a tab (the rest open on top)
function PAGE_IDS() as object
  if m.pageIds <> invalid then return m.pageIds
  out = ["explore", "movies", "shows"]
  for each k in ["football", "wrestling"]
    n = CreateObject("roSGNode", pageComp(k))
    if n <> invalid then out.push(k)
  end for
  m.pageIds = out
  return out
end function

function pageComp(k as string) as string
  if k = "football" then return "FootballPage"
  return "WrestlingPage"
end function

function isPage(id as string) as boolean
  for each k in PAGE_IDS()
    if k = id then return true
  end for
  return false
end function

sub buildHeader()
  p = thm()
  if isTrue(p.mid) then
    buildMidHeader()
    return
  end if
  m.hdr = grp(m.ui)
  lbl(m.hdr, 110, 52, "For you", 78, "s", p.text)
  m.tabs = []
  defs = [{id: "explore", t: "Explore"}, {id: "movies", t: "Movies"}, {id: "shows", t: "Shows"}, {id: "jtv", t: "Jelly TV"}, {id: "guide", t: "IPTV"}]
  for each pid in PAGE_IDS()
    if pid = "football" then defs.push({id: "football", t: "Football"})
    if pid = "wrestling" then defs.push({id: "wrestling", t: "Wrestling"})
  end for
  defs.push({id: "search", t: "Search movies", icon: "search"})
  for each d in defs
    g = grp(m.hdr, 0, 172)
    t = {id: d.id, g: g, outline: isTrue(d.outline)}
    if t.outline then
      t.ob = rbox(g, 0, 0, 10, 58, 29, p.glass)
      t.oe = edge(g, "thin29", 0, 0, 10, 58, p.glassB)
    end if
    t.bg = rbox(g, 0, 0, 10, 58, 29, p.pill)
    t.bg.visible = false
    x = 22
    if d.icon <> invalid then
      t.ic = icon(g, d.icon, 22, 15, 28, p.muted)
      x = 60
    end if
    t.l = lbl(g, x, 10, d.t, 31, "r", p.muted)
    t.lx = x
    m.tabs.push(t)
  end for
  m.tools = []
  names = ["refresh", "settings"]
  for i = 0 to names.count() - 1
    g = grp(m.hdr, 1648 + i * 90, 62)
    o = {id: names[i], g: g}
    o.bg = rbox(g, 0, 0, 72, 72, 32, p.glass)
    o.ed = edge(g, "thin36", 0, 0, 72, 72, p.glassB)
    o.ic = icon(g, names[i], 21, 21, 30, p.text)
    g.scaleRotateCenter = [36, 36]
    m.tools.push(o)
  end for
  m.stats = grp(m.hdr, 0, 156)
  layoutTabs()
  tick()
end sub

sub layoutTabs()
  p = thm()
  if isTrue(p.mid) then
    layoutMid()
    return
  end if
  x = 90
  for each t in m.tabs
    vis = true
    if t.id = "search" then vis = (m.curTab = "movies" or m.curTab = "shows")
    t.g.visible = vis
    if vis then
      if t.id = "search" then
        x = x + 6
        if m.curTab = "movies" then t.l.text = "Search movies" else t.l.text = "Search shows"
      end if
      active = (t.id = m.curTab)
      if active then t.l.font = fnt("s", 31) else t.l.font = fnt("r", 31)
      w = t.lx + textW(t.l) + 22
      t.w = w
      t.bg.width = w
      if t.outline then
        t.ob.width = w
        t.oe.width = w
      end if
      t.g.translation = [x, 172]
      t.g.scaleRotateCenter = [w / 2, 29]
      x = x + w + 14
    end if
  end for
  paintHeader()
end sub

sub paintHeader()
  p = thm()
  if isTrue(p.mid) then
    paintMid()
    return
  end if
  focusedHdr = m.hdrF.hasFocus()
  for i = 0 to m.tabs.count() - 1
    t = m.tabs[i]
    f = focusedHdr and m.hz = "tabs" and m.hi = i
    t.bg.visible = f
    if f then
      t.l.color = p.pillText
      tween(t.g, "scale", [1.06, 1.06], 0.18)
    else
      if t.id = m.curTab then t.l.color = p.text else t.l.color = p.muted
      tween(t.g, "scale", [1.0, 1.0], 0.18)
    end if
    if t.ic <> invalid then t.ic.blendColor = t.l.color
  end for
  for i = 0 to m.tools.count() - 1
    o = m.tools[i]
    f = focusedHdr and m.hz = "tools" and m.hi = i
    if f then
      o.bg.blendColor = p.pill
      o.ic.blendColor = p.pillText
      tween(o.g, "scale", [1.14, 1.14], 0.18)
    else
      o.bg.blendColor = p.glass
      o.ic.blendColor = p.text
      tween(o.g, "scale", [1.0, 1.0], 0.18)
    end if
  end for
end sub

' film count · show count · ● user · clock (right-aligned under the buttons)
sub tick()
  if m.stats = invalid then return
  p = thm()
  if isTrue(p.mid) then
    m.mdClock.text = hm()
    m.mdClock.translation = [1760 - textW(m.mdClock), 47]
    u = acct().user
    if u = "" then u = "·"
    m.mdUser.text = UCase(Left(u, 1))
    return
  end if
  m.stats.removeChildrenIndex(m.stats.getChildCount(), 0)
  items = []
  if m.cnt <> invalid then
    items.push({ic: "film", t: toStr(m.cnt.MovieCount)})
    items.push({ic: "monitor", t: toStr(m.cnt.SeriesCount)})
  end if
  a = acct()
  if a.token <> "" then
    col = "0x8E8E93FF"
    if m.conn = "ok" then col = "0x30D158FF"
    if m.conn = "err" then col = "0xFF453AFF"
    items.push({dot: col, t: a.user})
  end if
  items.push({t: hm()})
  x = 1810
  for i = items.count() - 1 to 0 step -1
    it = items[i]
    l = lbl(m.stats, 0, 0, it.t, 22, "r", p.muted)
    w = textW(l)
    x = x - w
    l.translation = [x, 0]
    if it.ic <> invalid then
      x = x - 28
      icon(m.stats, it.ic, x, 3, 20, p.muted)
    else if it.dot <> invalid then
      x = x - 18
      icon(m.stats, "dot", x, 9, 10, it.dot)
    end if
    x = x - 26
  end for
end sub

function counts(p as dynamic) as dynamic
  if p <> invalid then
    if p.conn <> invalid then m.conn = p.conn
  end if
  if jfOn() then jf("counts", "/Items/Counts?UserId=" + acct().uid)
  tick()
  return invalid
end function

sub autoSignIn()
  c = m.global.cfg
  d = DEF_JF()
  if c.jfServer <> d.server or c.jfUser <> d.user then return
  body = FormatJson({"Username": d.user, "Pw": d.pw})
  api("autoauth", d.server + "/Users/AuthenticateByName", {method: "POST", body: body, headers: jfHeaders(""), timeout: 20000})
end sub

sub onApi(e as object)
  if not apiFresh(e) then return
  r = e.getData()
  if r.kind = "autoauth" then
    tok = toStr(gv(r.data, "AccessToken"))
    if r.ok and tok <> "" then
      c = m.global.cfg
      c.jfToken = tok
      c.jfUid = toStr(gv(gv(r.data, "User"), "Id"))
      setCfg(c)
      jfSwitched({})
    else
      toast({text: "Couldn't sign in to Jellyfin (" + toStr(r.code) + ") — check Settings"})
    end if
    return
  end if
  if r.kind = "counts" then
    if r.ok then
      m.cnt = r.data
      m.conn = "ok"
    else
      m.conn = "err"
    end if
    tick()
  end if
end sub

' ---------- pages ----------
function tabIndex(id as string) as integer
  for i = 0 to m.tabs.count() - 1
    if m.tabs[i].id = id then return i
  end for
  return 0
end function

sub showPage(id as string, force as boolean)
  m.curTab = id
  for each k in m.pages
    m.pages[k].visible = (k = id)
  end for
  if id <> "explore" then ambient({uri: ""})
  headerDown({down: false})
  layoutTabs()
  m.pages[id].callFunc("activate", {force: force})
  if m.cnt = invalid then counts({})
end sub

function openTab(p as dynamic) as dynamic
  showPage(p.id, false)
  focusHeader("tabs", tabIndex(p.id))
  return invalid
end function

sub focusHeader(z as string, i as integer)
  pg = m.pages[m.curTab]
  if pg <> invalid then pg.callFunc("blur", {})
  m.hz = z
  m.hi = i
  m.hdrF.setFocus(true)
  paintHeader()
end sub

function headerDown(p as dynamic) as dynamic
  if m.hdr = invalid then return invalid
  if isTrue(p.down) then
    tween(m.hdr, "opacity", 0.0, 0.25)
    tween(m.hdr, "translation", [0, -40], 0.25)
  else
    tween(m.hdr, "opacity", 1.0, 0.25)
    tween(m.hdr, "translation", [0, 0], 0.25)
  end if
  return invalid
end function

function ambient(p as dynamic) as dynamic
  if m.amb = invalid then return invalid
  u = toStr(p.uri)
  if u = "" or thm().light then
    tween(m.amb, "opacity", 0.0, 0.6)
  else
    if m.amb.uri <> u then m.amb.uri = u
    tween(m.amb, "opacity", 0.35, 0.8)
  end if
  return invalid
end function

' the account changed (secret toggle / new sign-in): drop everything loaded and reload
function jfSwitched(p as dynamic) as dynamic
  m.cnt = invalid
  for each k in m.pages
    m.pages[k].callFunc("reset", {})
  end for
  m.pages[m.curTab].callFunc("activate", {force: true})
  counts({})
  return invalid
end function

sub hardRefresh()
  if not jfOn() then
    toast({text: "Sign in to Jellyfin in Settings first"})
    return
  end if
  jf("refresh", "/Library/Refresh", {method: "POST", keep: true})
  ns = nowSec()
  m.global.imgv = "&v=" + ns.ToStr()
  toast({text: "Refreshing Jellyfin metadata…"})
  jfSwitched({})
  live = m.global.live
  if ipOn() then live.callFunc("load", {force: true})
end sub

sub onTheme()
  build()
  for each e in m.stack
    e.node.callFunc("onReturn", {theme: true})
  end for
end sub

' ---------- overlays ----------
function push(p as object) as dynamic
  v = CreateObject("roSGNode", p.view)
  if v = invalid then return invalid
  ' players draw over the video, so hide whatever is underneath them
  full = (p.view = "VodPlayer" or p.view = "LivePlayer")
  if full then
    for each e in m.stack
      e.node.visible = false
    end for
    m.ui.visible = false
  end if
  m.stack.push({node: v, focus: focusedNode(), full: full})
  m.layer.appendChild(v)
  v.callFunc("open", p)
  return v
end function

function pop(p as dynamic) as dynamic
  if m.stack.count() = 0 then return invalid
  e = m.stack.pop()
  m.layer.removeChild(e.node)
  if e.full then
    for each x in m.stack
      x.node.visible = true
    end for
    m.ui.visible = true
  end if
  if m.stack.count() > 0 then
    top = m.stack.peek()
    if e.focus <> invalid then e.focus.setFocus(true) else top.node.setFocus(true)
    top.node.callFunc("onReturn", {})
  else
    if e.focus <> invalid then
      e.focus.setFocus(true)
    else
      m.hdrF.setFocus(true)
    end if
    if m.hdrF.hasFocus() then paintHeader()
    m.pages[m.curTab].callFunc("onReturn", {})
  end if
  return invalid
end function

function focusedNode() as object
  n = m.top
  while true
    f = n.focusedChild
    if f = invalid then exit while
    if f.isSameNode(n) then exit while
    n = f
  end while
  return n
end function

function toast(p as dynamic) as dynamic
  pal = thm()
  m.top.removeChild(m.toastG)
  m.toastG = grp(m.top)
  l = lbl(m.toastG, 34, 18, toStr(p.text), 25, "r", pal.text)
  w = textW(l) + 68
  b = rbox(invalid, 0, 0, w, 66, 32, pal.glassS)
  m.toastG.insertChild(b, 0)
  ed = edge(m.toastG, "thin32", 0, 0, w, 66, pal.glassB)
  ed.opacity = 0.9
  m.toastG.removeChild(l)
  m.toastG.appendChild(l)
  m.toastG.translation = [(1920 - w) / 2, 30]
  m.toastG.opacity = 0
  tween(m.toastG, "opacity", 1.0, 0.3)
  tween(m.toastG, "translation", [(1920 - w) / 2, 60], 0.3)
  restart(m.toastT)
  return invalid
end function

sub hideToast()
  tween(m.toastG, "opacity", 0.0, 0.3)
end sub

' ---------- keys (header + routing) ----------
function onKeyEvent(key as string, press as boolean) as boolean
  if not press then return false
  if m.stack.count() > 0 then return true
  ' nothing has focus yet (just launched): the key goes to the top bar
  if focusedNode().isSameNode(m.top) then
    m.hdrF.setFocus(true)
    paintHeader()
  end if
  if not m.hdrF.hasFocus() then
    ' a page let this key through
    if key = "up" or key = "back" then
      focusHeader("tabs", tabIndex(m.curTab))
      return true
    end if
    return true
  end if
  if key = "left" then
    if m.hz = "tabs" then
      i = m.hi - 1
      while i >= 0
        if m.tabs[i].g.visible then exit while
        i = i - 1
      end while
      if i >= 0 then focusHeader("tabs", i)
    else
      if m.hi > 0 then
        focusHeader("tools", m.hi - 1)
      else
        focusHeader("tabs", lastTab())
      end if
    end if
  else if key = "right" then
    if m.hz = "tabs" then
      i = m.hi + 1
      while i < m.tabs.count()
        if m.tabs[i].g.visible then exit while
        i = i + 1
      end while
      if i < m.tabs.count() then
        focusHeader("tabs", i)
      else if m.tools.count() > 0 then
        focusHeader("tools", 0)
      end if
    else if m.hi < m.tools.count() - 1 then
      focusHeader("tools", m.hi + 1)
    end if
  else if key = "up" then
    if m.hz = "tabs" and m.tools.count() > 0 then focusHeader("tools", m.tools.count() - 1)
  else if key = "down" then
    if m.hz = "tools" then
      focusHeader("tabs", tabIndex(m.curTab))
    else
      downIntoPage()
    end if
  else if key = "OK" then
    if m.hz = "tools" then
      if m.tools[m.hi].id = "settings" then push({view: "SettingsView"}) else hardRefresh()
    else
      t = m.tabs[m.hi]
      if t.id = "settings" then
        push({view: "SettingsView"})
      else if t.id = "refresh" then
        hardRefresh()
      else if t.id = "guide" then
        push({view: "GuideView"})
      else if t.id = "jtv" then
        if jfOn() then push({view: "JellyTV"}) else toast({text: "Connect Jellyfin in Settings to get Jelly TV"})
      else if t.id = "search" then
        md = m.curTab
        if md <> "shows" then md = "movies"
        push({view: "SearchView", mode: md})
      else
        if t.id <> m.curTab then showPage(t.id, false)
        downIntoPage()
      end if
    end if
  else if key = "back" then
    if m.curTab <> "explore" then
      showPage("explore", false)
      focusHeader("tabs", 0)
    else if m.hz <> "tabs" or m.hi <> 0 then
      focusHeader("tabs", 0)
    else
      now = msNow()
      if now - m.exitAt < 2500 then return false
      m.exitAt = now
      toast({text: "Press Back again to exit"})
    end if
  else if key = "options" then
    push({view: "SettingsView"})
  end if
  return true
end function

function lastTab() as integer
  for i = m.tabs.count() - 1 to 0 step -1
    if m.tabs[i].g.visible then return i
  end for
  return 0
end function

sub downIntoPage()
  pg = m.pages[m.curTab]
  if pg.callFunc("takeFocus", {}) = true then paintHeader()
end sub

' ---------- Midnight top bar: brand · Home Movies Shows Jelly TV IPTV · search reload settings · clock · avatar ----------
sub buildMidHeader()
  m.hdr = grp(m.ui)
  tb = pic(m.hdr, 0, 0, 1920, 128, "scaleToFill")
  tb.uri = "pkg:/images/md_top.png"
  br = pic(m.hdr, 80, 42, 38, 38, "scaleToFill")
  br.uri = "pkg:/images/md_brand.png"
  bl = lbl(m.hdr, 132, 42, "TV Home", 30, "b", "0xF4F6FFFF")
  m.navX = 132 + textW(bl) + 40
  m.tabs = []
  m.tools = []
  defs = [{id: "explore", t: "Home"}, {id: "movies", t: "Movies"}, {id: "shows", t: "Shows"}, {id: "jtv", t: "Jelly TV"}]
  if ipOn() then defs.push({id: "guide", t: "IPTV"})
  for each pid in PAGE_IDS()
    if pid = "football" then defs.push({id: "football", t: "Football"})
    if pid = "wrestling" then defs.push({id: "wrestling", t: "Wrestling"})
  end for
  defs.push({id: "search", t: "Search", icon: "search"})
  defs.push({id: "refresh", t: "Reload", icon: "refresh"})
  defs.push({id: "settings", t: "Settings", icon: "settings"})
  for each d in defs
    g = grp(m.hdr, 0, 34)
    t = {id: d.id, g: g, outline: false}
    t.bg = rbox(g, 0, 0, 10, 54, 27, "0x4F7CFFFF")
    t.bg.visible = false
    t.ul = rect(g, 20, 48, 10, 4, "0x4F7CFFFF")
    t.ul.visible = false
    if d.icon <> invalid then t.ic = icon(g, d.icon, 20, 15, 24, "0x8D96B8FF")
    t.l = lbl(g, 20, 13, d.t, 24, "s", "0x8D96B8FF")
    t.lx = 20
    m.tabs.push(t)
  end for
  m.mdClock = lbl(m.hdr, 0, 13, "", 26, "s", "0xF4F6FFFF")
  m.mdClock.translation = [1600, 47]
  ug = grp(m.hdr, 1790, 36)
  av = pic(ug, 0, 0, 50, 50, "scaleToFill")
  av.uri = "pkg:/images/md_user.png"
  m.mdUser = lbl(ug, 0, 0, "", 22, "b", "0xFFFFFFFF", 50, 50)
  m.mdUser.horizAlign = "center"
  m.mdUser.vertAlign = "center"
  m.stats = m.hdr
  layoutTabs()
  tick()
  m.mdClock.translation = [1760 - textW(m.mdClock), 47]
end sub

sub layoutMid()
  focusedHdr = m.hdrF.hasFocus()
  x = m.navX
  for i = 0 to m.tabs.count() - 1
    t = m.tabs[i]
    f = focusedHdr and m.hi = i
    if t.ic <> invalid then
      ' icon buttons show their name only while you're on them
      t.l.visible = f
      t.l.translation = [56, 13]
      w = 64
      if f then w = 56 + textW(t.l) + 20
    else
      w = 20 + textW(t.l) + 20
    end if
    t.w = w
    t.bg.width = w
    t.ul.width = w - 40
    t.g.translation = [x, 34]
    t.g.scaleRotateCenter = [w / 2, 27]
    t.g.visible = true
    x = x + w + 4
  end for
  paintMid()
end sub

sub paintMid()
  focusedHdr = m.hdrF.hasFocus()
  ' icon buttons change width when focused
  need = false
  for i = 0 to m.tabs.count() - 1
    t = m.tabs[i]
    if t.ic <> invalid then
      if t.l.visible <> (focusedHdr and m.hi = i) then need = true
    end if
  end for
  if need and not isTrue(m.inLayout) then
    m.inLayout = true
    layoutMid()
    m.inLayout = false
    return
  end if
  for i = 0 to m.tabs.count() - 1
    t = m.tabs[i]
    f = focusedHdr and m.hi = i
    t.bg.visible = f
    t.ul.visible = (not f) and t.id = m.curTab
    if f then
      t.l.color = "0xFFFFFFFF"
      tween(t.g, "scale", [1.06, 1.06], 0.15)
    else
      if t.id = m.curTab then t.l.color = "0xFFFFFFFF" else t.l.color = "0x8D96B8FF"
      tween(t.g, "scale", [1.0, 1.0], 0.15)
    end if
    if t.ic <> invalid then t.ic.blendColor = t.l.color
  end for
end sub
