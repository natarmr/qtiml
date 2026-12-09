#!/usr/bin/env python3
"""Compare math kernel raw output from qemu against NumPy.

Layout (552 bytes, see scripts/test_math_a64.sh):
  0..63    expf  16 f32
  64..191  sincos: 8 f64 sin @64, 8 f64 cos @128
  320..383 log_f64 4 f64
  384..447 exp_f64 4 f64
  448..511 rmsnorm 16 f32
  480..495 silu_mul 4 f32
  496..511 softmax 8 f32
  512..527 rope_apply 8 f32
  528..551 argmax 3 u64
"""
import sys
import numpy as np
b = open(sys.argv[1], 'rb').read()
def f32(off, n): return np.frombuffer(b, '<f4', n, off)
def f64(off, n): return np.frombuffer(b, '<f8', n, off)

exp_in = np.array([0,1,-1,0.5,-0.5,2,-2,10,-10,88,-87,0.001,-0.001,5.5,-5.5,20], dtype=np.float32)
got = f32(0,16); ref = np.exp(exp_in.astype(np.float64)).astype(np.float32)
err = np.abs(got-ref)/np.maximum(np.abs(ref),1e-38)
print(f'expf   max_rel={err.max():.3e} (upstream 1.39e-07)')

angles = np.array([0,1,-1,np.pi,0.5,100,-12345.678,1e6], dtype=np.float64)
s, c = f64(64,8), f64(192,8)
print(f'sin    max_abs={np.abs(s-np.sin(angles)).max():.3e}  cos max_abs={np.abs(c-np.cos(angles)).max():.3e}')

lr = np.array([1.,2.,0.5,10.])
print(f'log    max_abs={np.abs(f64(320,4)-np.log(lr)).max():.3e}')
print(f'exp64  max_abs={np.abs(f64(384,4)-np.exp(lr)).max():.3e}')

x = np.array([0.5,-1.5,2.5,-3.5,4.5,-5.5,6.5,-7.5,8.5,-9.5,10.5,-11.5,12.5,-13.5,14.5,-15.5], np.float32)
w = np.array([1,0.9,0.8,0.7,0.6,0.5,0.4,0.3,0.2,0.1,0.05,0.15,0.25,0.35,0.45,0.55], np.float32)
ref = x/np.sqrt((x**2).mean()+1e-6)*w
print(f'rmsnorm max_abs={np.abs(f32(448,8)-ref[:8]).max():.3e}')

g = np.array([-3,-0.5,0.5,3], np.float32); u = np.array([1,2,3,4], np.float32)
ref = g/(1+np.exp(-g))*u
print(f'silu   max_abs={np.abs(f32(480,4)-ref).max():.3e}')

sm = np.array([1,2,3,4,3,2,1,0], np.float32); ref = np.exp(sm-sm.max()); ref /= ref.sum()
print(f'softmax max_abs={np.abs(f32(496,8)-ref).max():.3e}')

v = np.array([1,2,3,4,5,6,7,8], np.float32).reshape(2,4)
c=np.array([0.9,0.8]); si=np.array([0.1,0.2])
ref = v.copy()
for h in range(2):
 a=v[h,:2].copy(); bb=v[h,2:].copy()
 ref[h,:2]=a*c-bb*si; ref[h,2:]=a*si+bb*c
print(f'rope   max_abs={np.abs(f32(528,8).reshape(2,4)-ref).max():.3e}')

am = np.frombuffer(b, '<u8', 3, 576)
print(f'argmax got={am.tolist()} ref=[1,3,0]')
