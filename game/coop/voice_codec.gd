class_name VoiceCodec
extends RefCounted
## Tiny free voice compression for proximity chat: IMA ADPCM, 4 bits a
## sample. 16 kHz mono speech goes from 32 KB/s (raw 16-bit) to 8 KB/s, and
## only while someone is actually talking. Each 20 ms packet carries its own
## starting state, so a lost packet is just 20 ms of silence, never noise.
##
## (Steam has its own Opus voice codec, Steam.getVoice/decompressVoice. It
## sounds better and is smaller; CoopVoice.STEAM_VOICE is the hook for
## switching to it once the game runs on Steam for real.)

const RATE := 16000
const FRAME := 320           # samples per packet = 20 ms
const HEADER := 6            # seq u16, predictor s16, step index u8, flags u8

const _STEPS := [7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 19, 21, 23, 25, 28, 31,
	34, 37, 41, 45, 50, 55, 60, 66, 73, 80, 88, 97, 107, 118, 130, 143, 157,
	173, 190, 209, 230, 253, 279, 307, 337, 371, 408, 449, 494, 544, 598, 658,
	724, 796, 876, 963, 1060, 1166, 1282, 1411, 1552, 1707, 1878, 2066, 2272,
	2499, 2749, 3024, 3327, 3660, 4026, 4428, 4871, 5358, 5894, 6484, 7132,
	7845, 8630, 9493, 10442, 11487, 12635, 13899, 15289, 16818, 18500, 20350,
	22385, 24623, 27086, 29794, 32767]
const _INDEX_ADJ := [-1, -1, -1, -1, 2, 4, 6, 8]

## Encoder state carries over between packets so there is no "restart" click.
var _pred := 0
var _index := 0


## samples: FRAME floats in -1..1. Returns one packet.
func encode(samples: PackedFloat32Array, seq: int, flags: int = 0) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(HEADER + (samples.size() + 1) / 2)
	out.encode_u16(0, seq & 0xffff)
	out.encode_s16(2, _pred)
	out[4] = _index
	out[5] = flags & 0xff
	var pred := _pred
	var index := _index
	var byte := 0
	for i in samples.size():
		var s := clampi(int(samples[i] * 32767.0), -32768, 32767)
		var step: int = _STEPS[index]
		var diff := s - pred
		var code := 0
		if diff < 0:
			code = 8
			diff = -diff
		var delta := step >> 3
		if diff >= step:
			code |= 4
			diff -= step
			delta += step
		if diff >= step >> 1:
			code |= 2
			diff -= step >> 1
			delta += step >> 1
		if diff >= step >> 2:
			code |= 1
			delta += step >> 2
		pred = clampi(pred - delta if code & 8 else pred + delta, -32768, 32767)
		index = clampi(index + _INDEX_ADJ[code & 7], 0, 88)
		if i & 1 == 0:
			byte = code
		else:
			out[HEADER + (i >> 1)] = byte | (code << 4)
	if samples.size() & 1:
		out[HEADER + (samples.size() >> 1)] = byte
	_pred = pred
	_index = index
	return out


## Returns the packet's samples (floats -1..1), or an empty array if broken.
static func decode(pkt: PackedByteArray) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	if pkt.size() <= HEADER:
		return out
	var pred := pkt.decode_s16(2)
	var index := clampi(pkt[4], 0, 88)
	var n := (pkt.size() - HEADER) * 2
	out.resize(n)
	for i in n:
		var b: int = pkt[HEADER + (i >> 1)]
		var code := (b & 0x0f) if i & 1 == 0 else (b >> 4)
		var step: int = _STEPS[index]
		var delta := step >> 3
		if code & 4:
			delta += step
		if code & 2:
			delta += step >> 1
		if code & 1:
			delta += step >> 2
		pred = clampi(pred - delta if code & 8 else pred + delta, -32768, 32767)
		index = clampi(index + _INDEX_ADJ[code & 7], 0, 88)
		out[i] = pred / 32768.0
	return out


static func seq_of(pkt: PackedByteArray) -> int:
	return pkt.decode_u16(0) if pkt.size() >= 2 else 0


static func flags_of(pkt: PackedByteArray) -> int:
	return pkt[5] if pkt.size() > 5 else 0


static func rms(samples: PackedFloat32Array) -> float:
	if samples.is_empty():
		return 0.0
	var sum := 0.0
	for s in samples:
		sum += s * s
	return sqrt(sum / samples.size())
