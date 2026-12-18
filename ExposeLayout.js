.pragma library

// Pure layout maths for the exposé grid, kept apart from the QML so it can be tested with node.

var MIN_ASPECT = 0.45
var MAX_ASPECT = 3.2

function clampAspect(aspect) {
  var value = Number(aspect)
  if (!isFinite(value) || value <= 0) return 1.6
  return Math.max(MIN_ASPECT, Math.min(MAX_ASPECT, value))
}

// Splits items into at most `rows` consecutive rows of roughly equal total width.
function splitRows(aspects, rows) {
  var total = 0
  for (var i = 0; i < aspects.length; i++) total += aspects[i]
  var out = []
  var before = 0
  for (var j = 0; j < aspects.length; j++) {
    var middle = before + aspects[j] / 2
    var row = Math.min(rows - 1, Math.floor(middle / total * rows))
    if (out.length === 0 || out[out.length - 1].row !== row) out.push({ row: row, items: [] })
    out[out.length - 1].items.push(j)
    before += aspects[j]
  }
  return out.map(function(entry) { return entry.items })
}

// Returns one { x, y, w, h, row } per item: every thumbnail has the same height, keeps its
// window's aspect ratio, and the row count is the one that makes thumbnails largest.
function layout(rawAspects, width, height, gap, labelHeight, maxTileHeight) {
  var count = rawAspects.length
  if (count === 0 || width <= 0 || height <= 0) return []
  var aspects = rawAspects.map(clampAspect)

  var best = null
  for (var rows = 1; rows <= count; rows++) {
    var split = splitRows(aspects, rows)
    var tileHeight = Math.min(maxTileHeight, (height - gap * (split.length - 1)) / split.length - labelHeight)
    for (var r = 0; r < split.length; r++) {
      var sum = 0
      for (var k = 0; k < split[r].length; k++) sum += aspects[split[r][k]]
      tileHeight = Math.min(tileHeight, (width - gap * (split[r].length - 1)) / sum)
    }
    if (tileHeight > 0 && (!best || tileHeight > best.tileHeight + 0.5)) best = { tileHeight: tileHeight, split: split }
  }
  if (!best) return []

  var tiles = new Array(count)
  var h = Math.floor(best.tileHeight)
  var totalHeight = best.split.length * (h + labelHeight) + gap * (best.split.length - 1)
  var y = Math.round((height - totalHeight) / 2)
  for (var row = 0; row < best.split.length; row++) {
    var items = best.split[row]
    var rowWidth = gap * (items.length - 1)
    for (var a = 0; a < items.length; a++) rowWidth += Math.floor(aspects[items[a]] * h)
    var x = Math.round((width - rowWidth) / 2)
    for (var b = 0; b < items.length; b++) {
      var w = Math.floor(aspects[items[b]] * h)
      tiles[items[b]] = { x: x, y: y, w: w, h: h, row: row }
      x += w + gap
    }
    y += h + labelHeight + gap
  }
  return tiles
}

// The item in the row above (delta -1) or below (delta 1) whose centre is closest, or the
// same index when there is no such row.
function vertical(tiles, index, delta) {
  var current = tiles[index]
  if (!current) return index
  var centre = current.x + current.w / 2
  var best = index
  var bestDistance = Infinity
  for (var i = 0; i < tiles.length; i++) {
    if (!tiles[i] || tiles[i].row !== current.row + delta) continue
    var distance = Math.abs(tiles[i].x + tiles[i].w / 2 - centre)
    if (distance < bestDistance) {
      bestDistance = distance
      best = i
    }
  }
  return best
}

// Case-insensitive match of every word in the query against the window's app and title.
function matches(query, appClass, title) {
  var words = String(query || "").toLowerCase().split(/\s+/)
  var hay = (String(appClass || "") + " " + String(title || "")).toLowerCase()
  for (var i = 0; i < words.length; i++) {
    if (words[i] && hay.indexOf(words[i]) < 0) return false
  }
  return true
}
