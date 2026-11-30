# @name    Kuai Kuai TW
# @desc    Unofficial. The green snack-bag charm Taiwan's engineers put on servers so they behave. Shows your own blessing (e.g. 設備乖乖, 上線乖乖), catches bugs, warns when the bag is past its best-before date. Press the knob to pray
# @author  patw
# @version 1.0.0
# @display 52x16
# @config  words  text   "Phrases 造句"              default="設備乖乖,上線乖乖" maxlen=200 group=Charm help="Your blessings, separated by commas. Up to 4 Chinese characters fit, longer ones scroll"
# @config  exp    text   "Best before 有效期限"       default="" group=Charm help="YYYY-MM-DD. Expired = grey bag, bugs get through. Press the knob to renew. Empty = never"
# @config  ink    color  "Text colour 文字顏色"       default=#FFFFFF group=Display help="The characters 乖 are always green"
# @config  flip   number "Seconds per phrase 每句秒數" default=5 min=2 max=30 unit=s group=Display help="Long phrases stay until they have scrolled through"
# @config  bugs   number "Bug patrol 抓蟲間隔"        default=25 min=0 max=300 unit=s group=Display help="How often a bug tries to sneak in. 0 = no bugs"
# @config  days   bool   "Show days left 顯示倒數天數" default=true group=Display help="Show 剩 N 天 in the status rotation. Expired is always shown"
# @config  tally  bool   "Show bug count 顯示抓蟲數" default=true group=Display help="Show the caught-bug count in the status rotation"
#
# Chinese glyphs: subset of Fusion Pixel Font 8px (Big5 common characters),
#   converted to a 9-byte-per-glyph bitmap. Copyright (c) 2022, TakWolf.
#   Includes glyphs from BoutiqueBitmap7x7 (2020-2022 Luke Liu) and
#   Misaki (Copyright (C) 2002-2021 Num Kadoma).
#   SIL Open Font License 1.1: https://openfontlicense.org
# Fan pixel art after the green Kuai Kuai sentence-pack bag. Kuai Kuai and its character belong to their owner.
import string

# 9 bytes per glyph: 2 bytes code point (big endian), 7 rows (MSB = left), sorted by code point.
# Split into chunks of GPC glyphs: one bytes object holds at most 32 KB on the clock.
var GPC = 1500
var FONT = [bytes("FONT_HEX")]
var NGLYPH = 0
for ch:FONT NGLYPH += size(ch) / 9 end
var BOX = [0x7E, 0x42, 0x42, 0x42, 0x42, 0x7E, 0]

# ---------- pixel art (16 x 16), one letter per colour ----------
# K outline  D shade  G bag green  L highlight  R red badge / 乖乖 mark  W white label
# B blue cap  S skin  E eyes (blink, laser)  M mouth  T teeth  Y yellow
var BAG = [
  ".K.K.K.K.K.K.K..",
  ".KLLLLGGGGGGDDK.",
  ".KGRRGGGBBRBBGK.",
  ".KRWWRGBBBBBBBK.",
  ".KGRRGBSSSSSSBK.",
  ".KLGGBBSESSESBK.",
  ".KLGGBBSESSESBK.",
  ".KLGGGGSTTTTSGK.",
  ".KLGGGGSMMMMSGK.",
  ".KGGGGGGSSSSGDK.",
  ".KGGGGGGGGGGGGK.",
  ".KGWWWWWWWWWWWK.",
  ".KGWWRRWWRRWWWK.",
  ".KDWWWWWWWWWWWK.",
  ".KDDDDDDDDDDDDK.",
  ".K.K.K.K.K.K.K.."]

var PAL = {"K": 0x208838, "D": 0x2CA848, "G": 0x52D058, "L": 0x98F078, "R": 0xFF2828, "W": 0xFFFFFF,
           "B": 0x2468FF, "S": 0xFFCC99, "E": 0x22222A, "M": 0xA82828, "T": 0xFFF8E8, "Y": 0xFFE020}

# Bug, two walking frames (5 x 3)
var BUG = [[".R.R.", "RRRRR", "R.R.R"], [".R.R.", "RRRRR", ".R.R."]]
# Heartbeat (y offset from the base line), one beat every 20 px
var ECG = [0, 0, 0, 0, 0, 0, -1, 0, 0, 1, -4, 2, 0, 0, 0, -1, -1, 0, 0, 0]

var GREEN = 0x3CFF5A
var GOLD = 0xFFD23C
var RED = 0xFF3A3A
var ORANGE = 0xFF8A00
var GRAY = 0x7A7A7A
var KUAI = 0x4E56  # 乖
var TX = 17       # text area starts here
var TW = 35       # and is this wide

class KuaiKuaiTW
  var phrases, lays, cur, since, per, ink, every
  var exp_day, today, days_left, date_at
  var bag_ok, bag_old
  var bug_x, bug_at, bug_state, bug_t, sparks, blocked
  var pray_at, prays, status_at, mode, msgs, renewed, show_days, show_tally

  def init()
    self.per = int(store.get("flip", 5)) * 1000
    if self.per < 2000 self.per = 2000 end
    self.every = int(store.get("bugs", 25)) * 1000
    self.ink = store.get("ink")
    if self.ink == nil || self.ink == 0 self.ink = 0xFFFFFF end
    var v = store.get("days")
    self.show_days = v == nil ? true : v
    v = store.get("tally")
    self.show_tally = v == nil ? true : v
    self.msgs = {}
    self.parse(store.get("words", "設備乖乖,上線乖乖"))
    self.exp_day = self.parse_date(store.get("exp", ""))
    self.today = nil
    self.days_left = nil
    self.date_at = -600000
    self.bag_ok = self.compile(false)
    self.bag_old = self.compile(true)
    self.cur = 0
    self.since = now_ms()
    self.bug_state = 0      # 0 none, 1 walking, 2 zapped (sparks), 3 got through
    self.bug_at = now_ms() + 6000
    self.bug_x = 52
    self.bug_t = 0
    self.sparks = []
    self.blocked = 0
    self.prays = 0
    self.pray_at = -100000
    self.renewed = false
    self.status_at = now_ms()
    self.mode = 0
  end

  # ---------- settings ----------

  def trim(s)
    var a = 0
    var b = size(s)
    while a < b && (s[a] == " " || s[a] == "\t") a += 1 end
    while b > a && (s[b - 1] == " " || s[b - 1] == "\t") b -= 1 end
    return a < b ? s[a .. b - 1] : ""
  end

  # Phrases separated by , ， 、 / |
  def parse(s)
    self.phrases = []
    self.lays = []
    if s == nil s = "" end
    s = str(s)
    for sep:["，", "、", "/", "|"]
      var parts = string.split(s, sep)
      s = ""
      for i:0 .. size(parts) - 1
        s += (i > 0 ? "," : "") + parts[i]
      end
    end
    for part:string.split(s, ",")
      var p = self.trim(part)
      if size(p) > 0 && size(self.phrases) < 12
        self.phrases.push(p)
        self.lays.push(nil)
      end
    end
    if size(self.phrases) == 0
      self.phrases.push("設備乖乖")
      self.lays.push(nil)
    end
  end

  # "2027-06-30", "2027/6/30", "20270630" -> day number, or nil
  def parse_date(s)
    if s == nil return nil end
    s = self.trim(str(s))
    if size(s) == 0 return nil end
    var nums = []
    var cur = ""
    for i:0 .. size(s) - 1
      var b = string.byte(s[i])
      if b >= 0x30 && b <= 0x39
        cur += s[i]
      elif size(cur) > 0
        nums.push(cur)
        cur = ""
      end
    end
    if size(cur) > 0 nums.push(cur) end
    if size(nums) == 1 && size(nums[0]) == 8
      var d = nums[0]
      nums = [d[0 .. 3], d[4 .. 5], d[6 .. 7]]
    end
    if size(nums) != 3 return nil end
    var y = int(nums[0])
    var m = int(nums[1])
    var d = int(nums[2])
    if y < 2000 || y > 2200 || m < 1 || m > 12 || d < 1 || d > 31 return nil end
    return self.civil(y, m, d)
  end

  # Days since 1970-01-01 (Howard Hinnant's days_from_civil)
  def civil(y, m, d)
    if m <= 2 y -= 1 end
    var era = y / 400
    var yoe = y - era * 400
    var mp = m > 2 ? m - 3 : m + 9
    var doy = (153 * mp + 2) / 5 + d - 1
    var doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
    return era * 146097 + doe - 719468
  end

  # Day number -> [y, m, d] (Howard Hinnant's civil_from_days)
  def from_days(z)
    z += 719468
    var era = z / 146097
    var doe = z - era * 146097
    var yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365
    var y = yoe + era * 400
    var doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
    var mp = (5 * doy + 2) / 153
    var d = doy - (153 * mp + 2) / 5 + 1
    var m = mp < 10 ? mp + 3 : mp - 9
    if m <= 2 y += 1 end
    return [y, m, d]
  end

  # Today as a day number in the device's time zone, or nil before the clock is set
  def get_today()
    try
      import global
      if global.contains("year") && global.contains("month") && global.contains("day")
        var y = global.year()
        if y >= 2020 return self.civil(y, global.month(), global.day()) end
      end
    except ..
    end
    try
      import global
      if global.contains("epoch_ms")
        var ep = global.epoch_ms() / 1000
        if ep > 1600000000 return (ep + 8 * 3600) / 86400 end  # no calendar API: assume Taiwan
      end
    except ..
    end
    return nil
  end

  def update_date(t)
    if t - self.date_at < 60000 return end
    self.date_at = t
    self.today = self.get_today()
    self.days_left = (self.exp_day != nil && self.today != nil) ? self.exp_day - self.today : nil
  end

  def expired() return self.days_left != nil && self.days_left < 0 end

  # Expired bag: dim grey version of a colour
  def grey(c)
    var l = (((c >> 16) & 0xFF) * 30 + ((c >> 8) & 0xFF) * 59 + (c & 0xFF) * 11) / 100
    l = l * 60 / 100
    if l < 0x18 l = 0x18 end
    return (l << 16) | (l << 8) | l
  end

  # BAG -> {"px": [[x, y, key, colour]...], "eyes": [...], "mouth": [...], "skin", "eye_top", "m_x0", "m_x1"}
  def compile(old)
    var px = []
    var eyes = []
    var mouth = []
    var top = 16
    var mx0 = 16
    var mx1 = -1
    for y:0 .. 15
      var r = BAG[y]
      for x:0 .. 15
        var k = r[x]
        if k == "." continue end
        var c = PAL[k]
        if old && k != "E" c = self.grey(c) end
        var p = [x, y, k, c]
        if k == "E"
          eyes.push(p)
          if y < top top = y end
        elif k == "M"
          mouth.push(p)
          if x < mx0 mx0 = x end
          if x > mx1 mx1 = x end
        else
          px.push(p)
        end
      end
    end
    var skin = PAL.find("S", PAL["G"])
    return {"px": px, "eyes": eyes, "mouth": mouth, "skin": old ? self.grey(skin) : skin,
            "eye_top": top, "m_x0": mx0, "m_x1": mx1}
  end

  # ---------- text ----------

  def utf8(s)
    var out = []
    var i = 0
    var n = size(s)
    while i < n
      var c = string.byte(s[i])
      if c < 0x80
        out.push(c)
        i += 1
      elif c >= 0xE0 && c < 0xF0 && i + 2 < n
        out.push(((c & 0x0F) << 12) | ((string.byte(s[i + 1]) & 0x3F) << 6) | (string.byte(s[i + 2]) & 0x3F))
        i += 3
      elif c >= 0xC0 && c < 0xE0 && i + 1 < n
        out.push(((c & 0x1F) << 6) | (string.byte(s[i + 1]) & 0x3F))
        i += 2
      elif c >= 0xF0
        out.push(0x25A1)
        i += 4
      else
        i += 1
      end
    end
    return out
  end

  def glyph(cp)
    var lo = 0
    var hi = NGLYPH - 1
    while lo <= hi
      var mid = (lo + hi) / 2
      var f = FONT[mid / GPC]
      var o = (mid % GPC) * 9
      var c = ((f[o] & 0xFF) << 8) | (f[o + 1] & 0xFF)   # bytes may read back signed
      if c == cp
        return [f[o + 2], f[o + 3], f[o + 4], f[o + 5], f[o + 6], f[o + 7], f[o + 8]]
      elif c < cp
        lo = mid + 1
      else
        hi = mid - 1
      end
    end
    return nil
  end

  # -> [width, [[x, glyph rows | ascii string, is 乖], ...]]; call only from draw()
  def layout(s)
    font("small")
    var items = []
    var run = ""
    var x = 0
    for cp:self.utf8(s)
      if cp < 0x80
        run += string.char(cp)
      else
        if size(run) > 0
          items.push([x, run, false])
          x += text_width(run) + 1
          run = ""
        end
        var g = self.glyph(cp)
        items.push([x, g != nil ? g : BOX, cp == KUAI])
        x += 9
      end
    end
    if size(run) > 0
      items.push([x, run, false])
      x += text_width(run)
    elif x > 0
      x -= 1        # no gap after the last character
    end
    return [x, items]
  end

  def msg(s)
    var l = self.msgs.find(s)
    if l == nil
      l = self.layout(s)
      self.msgs[s] = l
    end
    return l
  end

  # Draw a laid-out line: top at y, rows y..y+6 kept inside [ytop, ybot), columns inside [TX, 52)
  def draw_line(lay, x0, y, c, kc, ytop, ybot)
    for it:lay[1]
      var x = x0 + it[0]
      if x >= 52 || x < TX - 30 continue end
      var g = it[1]
      var col = it[2] ? kc : c
      if type(g) == "string"
        if x >= TX && y >= ytop && y + 7 <= ybot text(x, y + 6, g, col) end
      elif x > TX - 9
        for r:0 .. 6
          var py = y + r
          var b = g[r]
          if b != 0 && py >= ytop && py < ybot
            for k:0 .. 7
              if (b & (0x80 >> k)) != 0
                var px = x + k
                if px >= TX && px < 52 pixel(px, py, col) end
              end
            end
          end
        end
      end
    end
  end

  # ---------- app hooks ----------

  def should_show() return true end

  def page_ms(i)
    var l = self.lays[i]
    if l == nil || l[0] <= TW return self.per end
    var need = 1200 + (l[0] - TW) * 1000 / 16 + 1500
    return need > self.per ? need : self.per
  end

  def duration()
    var s = 0
    for i:0 .. size(self.phrases) - 1 s += self.page_ms(i) end
    return s < 5000 ? 5000 : s
  end

  def on_show()
    self.since = now_ms()
    self.cur = 0
    self.date_at = -600000
  end

  def pray()
    if now_ms() - self.pray_at < 400 return end   # one press may arrive as two events
    self.pray_at = now_ms()
    self.date_at = -600000
    self.update_date(self.pray_at)
    self.renewed = false
    if self.expired()
      self.renew()
    else
      self.prays += 1
    end
  end

  # Expired bag + press = a fresh bag, best before one year from today
  def renew()
    var ymd = self.from_days(self.today)
    var day = self.civil(ymd[0] + 1, ymd[1], ymd[2])
    ymd = self.from_days(day)
    var s = string.format("%04d-%02d-%02d", ymd[0], ymd[1], ymd[2])
    self.exp_day = day
    self.days_left = day - self.today
    self.renewed = true
    self.mode = 2
    self.status_at = now_ms() + 2500
    var saved = false
    try
      store.set("exp", s)
      saved = true
    except .. as e, m
      print("Kuai-Kuai-TW: renew not saved: " + str(e) + " " + str(m))
    end
    if saved print("Kuai-Kuai-TW: renewed, best before " + s) end
  end

  def on_button(btn)
    if btn == "select"
      self.pray()
      return true
    end
    return false
  end

  def on_button_event(btn, ev)
    if btn == "select" && ev == "press"
      self.pray()
      return true
    end
    return false
  end

  def on_knob(ev)
    var n = size(self.phrases)
    if ev == "press"
      self.pray()
      return true
    end
    if n <= 1 return false end
    if ev == "right" self.cur = (self.cur + 1) % n
    elif ev == "left" self.cur = (self.cur - 1 + n) % n
    else return false end
    self.since = now_ms()
    return true
  end

  def loop() end

  # ---------- drawing ----------

  # Mix two colours, a = 0..255 (0 = c1)
  def mix(c1, c2, a)
    var r = (((c1 >> 16) & 0xFF) * (255 - a) + ((c2 >> 16) & 0xFF) * a) / 255
    var g = (((c1 >> 8) & 0xFF) * (255 - a) + ((c2 >> 8) & 0xFF) * a) / 255
    var b = ((c1 & 0xFF) * (255 - a) + (c2 & 0xFF) * a) / 255
    return (r << 16) | (g << 8) | b
  end

  # 0..255..0 triangle wave with the given period
  def tri(t, period)
    var p = t % period
    var h = period / 2
    return p < h ? p * 255 / h : (period - p) * 255 / h
  end

  def draw_bag(t, ox, oy, old)
    var b = old ? self.bag_old : self.bag_ok
    var blink = !old && (t % 4300) < 140
    var look = (!old && self.bug_state == 1 && self.bug_x < 46) ? 1 : 0
    var zap = !old && self.bug_state == 2 && t - self.bug_t < 350
    var glow = old ? 0 : self.tri(t, 2600) / 3
    var skin = b["skin"]
    for p:b["px"]
      var c = p[3]
      if p[2] == "K" && glow > 0
        c = self.mix(c, 0x2EE05A, glow)   # charm aura breathing in the outline
      end
      pixel(ox + p[0], oy + p[1], c)
    end
    # Eyes and mouth go on top of skin, so they can move without leaving holes
    for p:b["eyes"] pixel(ox + p[0], oy + p[1], skin) end
    for p:b["mouth"] pixel(ox + p[0], oy + p[1], skin) end
    for p:b["eyes"]
      if (blink || old) && p[1] == b["eye_top"] continue end   # closed: lower row only
      pixel(ox + p[0] + look, oy + p[1], zap ? GREEN : p[3])   # laser eyes when zapping
    end
    for p:b["mouth"]
      var y = p[1]
      if old && (p[0] == b["m_x0"] || p[0] == b["m_x1"]) y += 1 end   # expired: frown
      pixel(ox + p[0], oy + y, p[3])
    end
  end

  # Twinkles around the bag
  def draw_twinkles(t)
    for s:[[0, 1, 0], [15, 4, 900], [0, 12, 1700], [15, 14, 2500]]
      var a = self.tri(t + s[2], 3400)
      if a > 140
        pixel(s[0], s[1], self.mix(0, 0xFFF2A0, (a - 140) * 255 / 115))
      end
    end
  end

  # Prayer: golden rays spin out of the bag, then fade
  def draw_rays(e)
    var fade = e < 1800 ? 255 : 255 - (e - 1800) * 255 / 700
    if fade <= 0 return end
    var rays = [[1, 0], [1, 1], [0, 1], [-1, 1], [-1, 0], [-1, -1], [0, -1], [1, -1]]
    var spin = (e / 120) % 2
    var len = e / 40
    if len > 12 len = 12 end
    var i = 0
    for d:rays
      if (i % 2) == spin
        for r:3 .. len
          var x = 8 + d[0] * (r + 4)
          var y = 8 + d[1] * r
          if x >= 0 && x < 17 && y >= 0 && y < 16
            pixel(x, y, self.mix(0, GOLD, fade * (16 - r) / 16))
          end
        end
      end
      i += 1
    end
  end

  def draw_bug(x, y, frame)
    var f = BUG[frame]
    for r:0 .. 2
      for k:0 .. 4
        if f[r][k] == "R"
          var px = x + k
          if px >= 0 && px < 52 pixel(px, y + r, r == 0 ? 0xFF8080 : RED) end
        end
      end
    end
  end

  # Bug patrol state machine
  def update_bug(t)
    if self.every <= 0 && self.bug_state == 0 return end
    if self.bug_state == 0
      if t >= self.bug_at
        self.bug_state = 1
        self.bug_x = 52
        self.bug_t = t
      end
    elif self.bug_state == 1
      self.bug_x = 52 - (t - self.bug_t) * 14 / 1000
      if !self.expired() && self.bug_x <= 30
        self.bug_state = 2
        self.bug_t = t
        self.blocked += 1
        self.sparks = []
        for d:[[-3, -2], [3, -3], [5, 0], [3, 3], [-2, 3], [-5, 0], [0, -4], [1, 4]]
          self.sparks.push([self.bug_x + 2, 12, d[0], d[1]])
        end
      elif self.bug_x < -6
        self.bug_state = 3
        self.bug_t = t
      end
    elif self.bug_state == 2 && t - self.bug_t > 900
      self.next_bug(t)
      if self.show_tally
        self.status_at = t
        self.mode = 1           # show the count right after a catch
      end
    elif self.bug_state == 3 && t - self.bug_t > 300
      self.next_bug(t)
    end
  end

  def next_bug(t)
    self.bug_state = 0
    var w = self.every
    if self.expired() w = w / 2 end    # an expired bag attracts bugs
    if w < 3000 w = 3000 end
    self.bug_at = t + w
  end

  def draw_bug_layer(t)
    if self.bug_state == 1
      self.draw_bug(self.bug_x, 11, (t / 150) % 2)
    elif self.bug_state == 2
      var e = t - self.bug_t
      if e < 350
        # zap beam from the bag's eye line to the bug, flickering
        var c = (e / 50) % 2 == 0 ? GREEN : 0xC8FFC8
        var x0 = 16
        var x1 = self.bug_x
        var y0 = self.bag_ok["eye_top"]
        var y1 = 12
        var n = x1 - x0
        if n < 1 n = 1 end
        for x:x0 .. x1
          pixel(x, y0 + (y1 - y0) * (x - x0) / n, c)
        end
        if e < 200 self.draw_bug(self.bug_x, 11, 0) end
      end
      var f = e - 200
      if f > 0
        var a = 255 - f * 255 / 700
        if a > 0
          for s:self.sparks
            var x = s[0] + s[2] * f / 300
            var y = s[1] + s[3] * f / 300
            if x >= TX && x < 52 && y >= 8 && y < 16
              pixel(x, y, self.mix(0, (f / 80) % 2 == 0 ? GOLD : 0xFFFFFF, a))
            end
          end
        end
      end
    end
  end

  # Bottom row (y 9..15)
  def draw_status(t)
    var old = self.expired()
    if t - self.status_at > 4000
      self.status_at = t
      self.mode = (self.mode + 1) % 3
      if self.mode == 1 && (!self.show_tally || old) self.mode = 2 end
      if self.mode == 2 && (self.days_left == nil || (!self.show_days && !old)) self.mode = 0 end
    end
    var m = self.mode
    if old && m == 1 m = 0 end

    if m == 0
      # heartbeat monitor sweeping left to right; flat when the bag has expired
      var w = 24
      var head = (t / 45) % w
      var py = -1
      for i:0 .. w - 1
        var age = (head - i + w) % w
        var a = 255 - age * 255 / w
        var dy = old ? 0 : ECG[(i + (t / 45 / w) * 7) % 20]
        var y = 13 + dy
        var c = self.mix(0, old ? 0x803030 : GREEN, a)
        if py >= 0
          var ya = py < y ? py : y
          var yb = py < y ? y : py
          for yy:ya .. yb pixel(TX + i, yy, c) end
        else
          pixel(TX + i, y, c)
        end
        py = y
      end
      if old
        self.draw_line(self.msg("過期"), 52 - 17, 9, RED, RED, 9, 16)
      else
        font("small")
        text(52 - text_width("OK"), 15, "OK", GREEN)
      end
    elif m == 1
      # no-bug sign: a crossed-out bug, then how many were caught
      self.draw_bug(TX + 1, 11, 0)
      for d:[[0, 0], [1, 1], [2, 2], [3, 3], [4, 4], [5, 5], [6, 6]]
        pixel(TX + d[0], 9 + d[1], 0xFFFFFF)
      end
      font("small")
      text(TX + 9, 15, "x" + str(self.blocked), 0xFFFFFF)
      text(52 - text_width("BUG"), 15, "BUG", GRAY)
    else
      var d = self.days_left
      if d < 0
        self.draw_line(self.msg("請換新"), TX, 9, RED, RED, 9, 16)
      else
        var c = d <= 30 ? ORANGE : 0xB8FFB0
        var lay = self.msg("剩")
        self.draw_line(lay, TX, 9, c, c, 9, 16)
        font("small")
        var x = TX + 10 + text(TX + 10, 15, str(d), c)
        self.draw_line(self.msg("天"), x + 1, 9, c, c, 9, 16)
      end
    end
  end

  def draw()
    clear()
    var t = now_ms()
    self.update_date(t)
    self.update_bug(t)
    var old = self.expired()
    var n = size(self.phrases)
    if self.cur >= n self.cur = 0 end
    if t - self.since >= self.page_ms(self.cur)
      self.cur = (self.cur + 1) % n
      self.since = t
    end

    # Bag: hops while praying, trembles when expired and a bug walks over it
    var e = t - self.pray_at
    var praying = e < 2500
    var oy = 0
    var ox = 0
    if praying
      var h = e % 600
      if e < 1800 && h < 300 oy = -(h < 150 ? h : 300 - h) / 50 end
      self.draw_rays(e)
    elif old && self.bug_state == 1 && self.bug_x < 18
      ox = (t / 60) % 2
    end
    if !old self.draw_twinkles(t) end
    self.draw_bag(t, ox, oy, old)

    # Top row: the blessing; slides in from below, scrolls when long
    if self.lays[self.cur] == nil self.lays[self.cur] = self.layout(self.phrases[self.cur]) end
    var lay = self.lays[self.cur]
    var el = t - self.since
    var y = el < 240 ? 7 - el * 7 / 240 : 0
    var off = 0
    if lay[0] > TW
      var s = el - 1200
      off = s > 0 ? s * 16 / 1000 : 0
      if off > lay[0] - TW off = lay[0] - TW end
    end
    var ink = old ? 0x9A9A9A : self.ink
    var kc = old ? GRAY : GREEN
    if praying && e < 2000
      ink = self.mix(GOLD, 0xFFFFFF, self.tri(e, 400))   # golden shimmer
      kc = ink
    end
    var x0 = lay[0] < TW ? TX + (TW - lay[0]) / 2 : TX
    self.draw_line(lay, x0 - off, y, ink, kc, 0, 8)

    # Bottom row: prayer message / bug / status
    if praying
      if old
        self.draw_line(self.msg("請換新"), TX, 9, RED, RED, 9, 16)
      elif self.renewed
        self.draw_line(self.msg("換新"), TX, 9, GREEN, GREEN, 9, 16)
        font("small")
        text(52 - text_width("OK"), 15, "OK", GREEN)
      else
        self.draw_line(self.msg("拜拜"), TX, 9, GOLD, GOLD, 9, 16)
        font("small")
        text(TX + 19, 15, "+" + str(self.prays), GOLD)
      end
    elif self.bug_state == 1 || self.bug_state == 2
      self.draw_bug_layer(t)
    else
      self.draw_status(t)
    end
  end
end
return KuaiKuaiTW()
