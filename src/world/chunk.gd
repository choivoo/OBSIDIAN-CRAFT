class_name Chunk
extends RefCounted
## 16 x 128 x 16 column. Pure data: rendering state lives in WorldRenderer.
## Cell index = y<<8 | z<<4 | x

const SX := 16
const H := 128
const SEC_H := 32
const SECS := 4
const SIZE := SX * SX * H
enum { GENERATING, READY, LIT }      # READY = blocks + self light, LIT = neighbour light merged

var cx: int
var cz: int
var state := GENERATING
var blocks := PackedInt32Array()
var light := PackedByteArray()       # sky<<4 | block
var max_y := 0
var biomes := PackedByteArray()      # biome index per column (z<<4 | x), used for tints and ambience
var rev := 0                         # bumped on every block/light write; invalidates in-flight jobs
var modified := false                # differs from generator output -> must be saved
var dirty_save := false             # changed since the last write to the store
var dirty := 0                       # bitmask of sections needing a new mesh
var busy := false                    # light job in flight
var special := PackedInt32Array()    # cells the server must track (growth, automation, spawners)
var spawns: Array = []               # entity spawns requested by the generator (first generation only)

static func key(x: int, z: int) -> Vector2i: return Vector2i(x >> 4, z >> 4)
