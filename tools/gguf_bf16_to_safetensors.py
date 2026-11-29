#!/usr/bin/env python3
"""Turn an unquantised (BF16 / F16 / F32) GGUF diffusion model into a .safetensors file, byte for byte.

Used by h3md-runpod.sh for the Qwen Image 2.1 UC BF16 model: the public repo has it only as a BF16 GGUF,
while the author's workflow (and the 2-step LoRA tuned on it) loads it as a BF16 safetensors with the
core UNet loader. No weights are changed: every tensor's bytes are copied as they are; only the
container changes (shape order reversed from GGUF's ne[] to row-major). Standard library only.

usage: gguf_bf16_to_safetensors.py <in.gguf> <out.safetensors>
       gguf_bf16_to_safetensors.py --header <in.gguf>     (print the safetensors header it would write)
"""
import json
import os
import shutil
import struct
import sys

GGML = {0: ("F32", 4), 1: ("F16", 2), 30: ("BF16", 2)}   # the only types this converter accepts
SCALAR = {0: "B", 1: "b", 2: "H", 3: "h", 4: "I", 5: "i", 6: "f", 7: "?", 10: "Q", 11: "q", 12: "d"}


class R:
    def __init__(self, f):
        self.f = f

    def u(self, fmt):
        n = struct.calcsize("<" + fmt)
        return struct.unpack("<" + fmt, self.f.read(n))[0]

    def s(self):
        return self.f.read(self.u("Q")).decode("utf-8")

    def val(self, t):
        if t == 8:
            return self.s()
        if t == 9:
            et, n = self.u("I"), self.u("Q")
            return [self.val(et) for _ in range(n)]
        return self.u(SCALAR[t])


def read_header(path):
    with open(path, "rb") as f:
        r = R(f)
        if f.read(4) != b"GGUF":
            raise SystemExit(f"{path}: not a GGUF file")
        version, n_t, n_kv = r.u("I"), r.u("Q"), r.u("Q")
        kv = {}
        for _ in range(n_kv):
            k = r.s()
            kv[k] = r.val(r.u("I"))
        tensors = []
        for _ in range(n_t):
            name = r.s()
            dims = [r.u("Q") for _ in range(r.u("I"))]
            typ, off = r.u("I"), r.u("Q")
            if typ not in GGML:
                raise SystemExit(f"{name}: GGML type {typ} is quantised - only BF16/F16/F32 can be copied")
            tensors.append((name, dims, typ, off))
        align = int(kv.get("general.alignment", 32))
        pos = f.tell()
        data_start = (pos + align - 1) // align * align
    return version, kv, tensors, data_start


def plan(tensors):
    header, out_off, copies = {}, 0, []
    # tensors in name order, as safetensors writers lay them out
    for name, dims, typ, off in sorted(tensors, key=lambda x: x[0]):
        dt, size = GGML[typ]
        n = 1
        for d in dims:
            n *= d
        nbytes = n * size
        header[name] = {"dtype": dt, "shape": list(reversed(dims)), "data_offsets": [out_off, out_off + nbytes]}
        copies.append((off, nbytes))
        out_off += nbytes
    return header, copies, out_off


def main():
    if len(sys.argv) == 3 and sys.argv[1] == "--header":
        _, kv, tensors, _ = read_header(sys.argv[2])
        print(json.dumps(plan(tensors)[0]))
        return
    src, dst = sys.argv[1:3]
    _, kv, tensors, data_start = read_header(src)
    header, copies, total = plan(tensors)
    header["__metadata__"] = {"source": os.path.basename(src), "converter": "runpod-h3md gguf_bf16_to_safetensors"}
    hb = json.dumps(header, separators=(",", ":")).encode()
    hb += b" " * (-len(hb) % 8)
    tmp = dst + ".part"
    with open(src, "rb") as fi, open(tmp, "wb") as fo:
        fo.write(struct.pack("<Q", len(hb)))
        fo.write(hb)
        for off, nbytes in copies:
            fi.seek(data_start + off)
            left = nbytes
            while left:
                b = fi.read(min(left, 64 << 20))
                if not b:
                    raise SystemExit("unexpected end of GGUF data")
                fo.write(b)
                left -= len(b)
    if os.path.getsize(tmp) != 8 + len(hb) + total:
        raise SystemExit("size check failed")
    os.replace(tmp, dst)
    print(f"ok {len(copies)} tensors, {total} bytes of weights -> {dst}")


if __name__ == "__main__":
    main()
