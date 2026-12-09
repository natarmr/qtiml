#!/usr/bin/env python3
"""Compare forward.elf logits against verify_ref.py's NumPy reference."""
import sys
import numpy as np
sys.path.insert(0, 'llm.asm/scripts')
from verify_ref import AsmBinModel

m = AsmBinModel('models/qwen3-0.6b-q8_0.asmbin')
max_len = 4
kc = np.zeros((m.n_layers, max_len, m.n_kv_heads, m.head_dim), np.float32)
vc = np.zeros_like(kc)
ref = m.forward_token(872, 0, kc, vc, compute_logits=True)
got = np.fromfile(sys.argv[1] if len(sys.argv)>1 else '/tmp/opencode/logits.bin', '<f4')
print('sizes', got.shape, ref.shape)
print('argmax got/ref', got.argmax(), ref.argmax())
print('max_abs', np.abs(got-ref).max(), 'mean_abs', np.abs(got-ref).mean())
cos = float(np.dot(got,ref)/(np.linalg.norm(got)*np.linalg.norm(ref)))
print('cosine', cos)
top5 = np.argsort(ref)[-5:][::-1]
print('ref top5', [(int(i), float(ref[i]), float(got[i])) for i in top5])
