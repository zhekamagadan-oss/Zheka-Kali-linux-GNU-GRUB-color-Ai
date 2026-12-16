"""Minimal fast X11 root/crop capture for the disposable Plymouth Xvfb tests."""
import ctypes
import numpy as np

class XImage(ctypes.Structure):
    _fields_ = [
        ('width', ctypes.c_int), ('height', ctypes.c_int),
        ('xoffset', ctypes.c_int), ('format', ctypes.c_int),
        ('data', ctypes.c_void_p),
        ('byte_order', ctypes.c_int), ('bitmap_unit', ctypes.c_int),
        ('bitmap_bit_order', ctypes.c_int), ('bitmap_pad', ctypes.c_int),
        ('depth', ctypes.c_int), ('bytes_per_line', ctypes.c_int),
        ('bits_per_pixel', ctypes.c_int),
        ('red_mask', ctypes.c_ulong), ('green_mask', ctypes.c_ulong),
        ('blue_mask', ctypes.c_ulong), ('obdata', ctypes.c_void_p),
    ]

class FastX11:
    def __init__(self, display=b':99'):
        self.x = ctypes.CDLL('libX11.so.6')
        self.x.XOpenDisplay.argtypes = [ctypes.c_char_p]
        self.x.XOpenDisplay.restype = ctypes.c_void_p
        self.x.XDefaultRootWindow.argtypes = [ctypes.c_void_p]
        self.x.XDefaultRootWindow.restype = ctypes.c_ulong
        self.x.XGetImage.argtypes = [ctypes.c_void_p, ctypes.c_ulong,
            ctypes.c_int, ctypes.c_int, ctypes.c_uint, ctypes.c_uint,
            ctypes.c_ulong, ctypes.c_int]
        self.x.XGetImage.restype = ctypes.POINTER(XImage)
        self.x.XDestroyImage.argtypes = [ctypes.POINTER(XImage)]
        self.x.XCloseDisplay.argtypes = [ctypes.c_void_p]
        self.display = self.x.XOpenDisplay(display)
        if not self.display:
            raise RuntimeError('Cannot open X display')
        self.root = self.x.XDefaultRootWindow(self.display)

    def capture(self, x, y, width, height):
        pointer = self.x.XGetImage(self.display, self.root, x, y, width, height,
                                   0xFFFFFFFFFFFFFFFF, 2)
        if not pointer:
            raise RuntimeError('XGetImage failed')
        try:
            image = pointer.contents
            if image.bits_per_pixel != 32:
                raise RuntimeError(f'Unexpected X11 bpp: {image.bits_per_pixel}')
            raw = ctypes.string_at(image.data, image.bytes_per_line * height)
            rows = np.frombuffer(raw, dtype=np.uint8).reshape(height, image.bytes_per_line)
            pixels = rows[:, :width * 4].reshape(height, width, 4)
            # Xvfb 24-bit TrueColor is B,G,R,X in native little-endian memory.
            if image.byte_order != 0:
                raise RuntimeError('This test helper expects little-endian Xvfb')
            return pixels[:, :, [2, 1, 0]].copy()
        finally:
            self.x.XDestroyImage(pointer)

    def close(self):
        if self.display:
            self.x.XCloseDisplay(self.display)
            self.display = None
