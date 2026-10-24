import ctypes,time,os
x=ctypes.CDLL('libX11.so.6')
x.XOpenDisplay.restype=ctypes.c_void_p
x.XDefaultRootWindow.argtypes=[ctypes.c_void_p];x.XDefaultRootWindow.restype=ctypes.c_ulong
x.XQueryTree.argtypes=[ctypes.c_void_p,ctypes.c_ulong,ctypes.POINTER(ctypes.c_ulong),ctypes.POINTER(ctypes.c_ulong),ctypes.POINTER(ctypes.POINTER(ctypes.c_ulong)),ctypes.POINTER(ctypes.c_uint)]
for f in ['XMapWindow','XRaiseWindow']:getattr(x,f).argtypes=[ctypes.c_void_p,ctypes.c_ulong]
x.XFlush.argtypes=[ctypes.c_void_p];x.XFree.argtypes=[ctypes.c_void_p]
d=x.XOpenDisplay(b':97');root=x.XDefaultRootWindow(d)
while True:
 r=ctypes.c_ulong();p=ctypes.c_ulong();ch=ctypes.POINTER(ctypes.c_ulong)();n=ctypes.c_uint()
 if x.XQueryTree(d,root,ctypes.byref(r),ctypes.byref(p),ctypes.byref(ch),ctypes.byref(n)):
  for i in range(n.value):x.XMapWindow(d,ch[i]);x.XRaiseWindow(d,ch[i])
  if ch:x.XFree(ch)
 x.XFlush(d);time.sleep(.02)
