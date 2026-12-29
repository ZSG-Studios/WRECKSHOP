"""Require distinct embedded PNG textures for the two gate material slots."""

import struct
import zlib

from foundry_glb import reference

from .fixtures import expect_refusal


def check_png(data):
    assert data[:8] == b"\x89PNG\r\n\x1a\n", "invalid PNG signature"
    offset = 8
    compressed = bytearray()
    header = palette = previous = None
    while True:
        assert offset + 12 <= len(data), "incomplete PNG chunk"
        length, kind = struct.unpack_from(">I4s", data, offset)
        end = offset + 8 + length
        assert end + 4 <= len(data), "incomplete PNG payload"
        assert zlib.crc32(data[offset + 4:end]) == struct.unpack_from(">I", data, end)[0], "PNG CRC mismatch"
        chunk = data[offset + 8:end]
        offset = end + 4
        if header is None:
            assert kind == b"IHDR" and length == 13, "missing PNG header"
            header = struct.unpack(">IIBBBBB", chunk)
        elif kind == b"PLTE":
            assert palette is None and not compressed and 0 < length <= 768 and length % 3 == 0
            palette = length // 3
        elif kind == b"IDAT":
            assert not compressed or previous == b"IDAT", "nonconsecutive PNG image data"
            compressed.extend(chunk)
        elif kind == b"IEND":
            assert not length and compressed and offset == len(data), "invalid PNG end"
            break
        else:
            assert kind[:1].islower(), "unexpected critical PNG chunk"
        previous = kind

    width, height, depth, colour, compression, filtering, interlace = header
    assert (width, height) == (2, 2), "gate textures must be 2x2"
    assert compression == filtering == 0 and interlace in (0, 1)
    channels = {0: 1, 2: 3, 3: 1, 4: 2, 6: 4}
    assert colour in channels and depth in (1, 2, 4, 8, 16)
    if colour == 3:
        assert depth <= 8 and palette and palette <= 2**depth
    elif colour != 0:
        assert depth >= 8
    # At 2x2 only Adam7 passes 1, 6 and 7 contain pixels.
    widths = (1, 1, 2) if interlace else (2, 2)
    rows = [1 + (pixels * channels[colour] * depth + 7) // 8 for pixels in widths]
    decoder = zlib.decompressobj()
    raw = decoder.decompress(compressed, sum(rows) + 1)
    assert decoder.eof and not decoder.unused_data and len(raw) == sum(rows), "invalid PNG image data"
    offset = 0
    for length in rows:
        assert raw[offset] <= 4, "invalid PNG scanline filter"
        offset += length


def image_range(glb, texture):
    image = reference(glb.doc["images"], texture["source"], "image")
    assert image["mimeType"] == "image/png" and "uri" not in image
    view = glb.view(image["bufferView"])
    start = view.get("byteOffset", 0)
    end = start + view["byteLength"]
    check_png(glb.binary[start:end])
    return start, end


def check_distinct_payloads(binary, base_range, finish_range):
    a, b = sorted((base_range, finish_range))
    assert a[1] <= b[0], "gate image byte ranges overlap"
    assert glb.binary[a[0]:a[1]] != glb.binary[b[0]:b[1]], "gate image payloads are identical"
    assert binary[a[0]:a[1]] != binary[b[0]:b[1]], "gate textures contain identical PNG bytes"


def check_images(glb, base, finish):
    assert base["source"] != finish["source"], "gate textures share an image"
    check_distinct_payloads(glb.binary, image_range(glb, base), image_range(glb, finish))


def check(fixtures):
    glb = fixtures.prop_glb
    document = glb.doc
    primitive = glb.primitive(document["nodes"][fixtures.panel_index])
    material = reference(document["materials"], primitive["material"], "material")
    pbr = material["pbrMetallicRoughness"]
    base_id = pbr["baseColorTexture"]["index"]
    finish_id = pbr["metallicRoughnessTexture"]["index"]
    assert base_id != finish_id
    base = reference(document["textures"], base_id, "base color texture")
    finish = reference(document["textures"], finish_id, "metallic roughness texture")
    check_images(glb, base, finish)
    aliased = dict(finish, source=base["source"])
    expect_refusal("gate textures share an image", check_images, glb, base, aliased)
    start, end = image_range(glb, base)
    payload = glb.binary[start:end]
    length = len(payload)
    expect_refusal(
        "gate textures contain identical PNG bytes", check_distinct_payloads,
        payload + payload, (0, length), (length, 2 * length),
    )
    expect_refusal("incomplete PNG chunk", check_png, b"\x89PNG\r\n\x1a\n")
