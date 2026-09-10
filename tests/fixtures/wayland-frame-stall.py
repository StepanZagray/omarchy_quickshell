# Fault injection on a private Wayland connection: a parked bar stops receiving
# frame callbacks, as an off-output/occluded surface may under a compositor.
import array, os, selectors, socket, struct, sys
from pathlib import Path
runtime, real_name, proxy_name = sys.argv[1:]
listen_path = Path(runtime) / proxy_name
listener = socket.socket(socket.AF_UNIX)
listener.bind(str(listen_path))
listener.listen(1)
listener.settimeout(15)
print('READY', flush=True)
client, _ = listener.accept()
server = socket.socket(socket.AF_UNIX)
server.connect(str(Path(runtime) / real_name))
sel = selectors.DefaultSelector()
sel.register(client, selectors.EVENT_READ, 'client')
sel.register(server, selectors.EVENT_READ, 'server')
objects = {1: 'wl_display'}
bars = set()
layers = {}
margins = {}
stalled = set()
callbacks = {}
withheld = set()
buffers = {'client': bytearray(), 'server': bytearray()}
pending_fds = []

def u32(data, offset):
    return struct.unpack_from('=I', data, offset)[0]

def string(data, offset):
    n = u32(data, offset)
    return (data[offset + 4:offset + 4 + n - 1].decode(), offset + 4 + (n + 3) // 4 * 4)

def track(data):
    obj, packed = struct.unpack_from('=II', data)
    op = packed & 65535
    kind = objects.get(obj)
    if kind == 'wl_display' and op == 1:
        objects[u32(data, 8)] = 'wl_registry'
    elif kind == 'wl_registry' and op == 0:
        interface, pos = string(data, 12)
        objects[u32(data, pos + 4)] = interface
    elif kind == 'wl_compositor' and op == 0:
        objects[u32(data, 8)] = 'wl_surface'
    elif kind == 'zwlr_layer_shell_v1' and op == 0:
        new = u32(data, 8)
        surface = u32(data, 12)
        namespace, _ = string(data, 24)
        objects[new] = 'zwlr_layer_surface_v1'
        layers[new] = surface
        if namespace == 'omarchy-bar':
            bars.add(surface)
    elif kind == 'zwlr_layer_surface_v1' and op == 3:
        top = struct.unpack_from('=i', data, 8)[0]
        surface = layers[obj]
        if surface in bars:
            margins[surface] = top
    # Layer-shell state takes effect only at wl_surface.commit.
    elif kind == 'wl_surface' and op == 6 and (obj in margins):
        if margins[obj] < 0:
            stalled.add(obj)
            print('STALL bar', obj, 'margin', margins[obj], flush=True)
        else:
            stalled.discard(obj)
    elif kind == 'wl_surface' and op == 3:
        callbacks[u32(data, 8)] = obj
    elif kind == 'wl_surface' and op == 0:
        bars.discard(obj)
        stalled.discard(obj)
        margins.pop(obj, None)
        print('DESTROY surface', obj, flush=True)

def frames(side, data):
    b = buffers[side]
    b.extend(data)
    out = bytearray()
    while len(b) >= 8:
        obj, packed = struct.unpack_from('=II', b)
        length = packed >> 16
        op = packed & 65535
        if length < 8:
            raise RuntimeError('invalid Wayland message')
        if len(b) < length:
            break
        message = bytes(b[:length])
        del b[:length]
        if side == 'client':
            track(message)
        elif obj == 1 and op == 1:
            deleted = u32(message, 8)
            # Starvation leaves the callback outstanding. Suppress delete_id
            # too, so the client cannot reuse an ID whose done is still withheld.
            if deleted in withheld:
                continue
            callbacks.pop(deleted, None)
        elif obj in callbacks and op == 0 and (callbacks[obj] in stalled):
            withheld.add(obj)
            print('DROP frame callback', obj, 'surface', callbacks[obj], flush=True)
            continue
        out.extend(message)
    return bytes(out)
try:
    while True:
        ready = sel.select(timeout=20)
        if not ready:
            raise TimeoutError('test client stalled')
        for key, _ in ready:
            src = key.fileobj
            side = key.data
            data, anc, flags, _ = src.recvmsg(65536, socket.CMSG_SPACE(256))
            if not data:
                sys.exit(0)
            fds = []
            for level, kind, values in anc:
                if level == socket.SOL_SOCKET and kind == socket.SCM_RIGHTS:
                    a = array.array('i')
                    a.frombytes(values[:len(values) // a.itemsize * a.itemsize])
                    fds.extend(a)
            parsed = frames(side, data)
            if side == 'client':
                dst = server
                payload = data
                send_fds = fds
            else:
                dst = client
                payload = parsed
                pending_fds.extend(fds)
                send_fds = pending_fds if payload else []
            if payload:
                rights = [(socket.SOL_SOCKET, socket.SCM_RIGHTS, array.array('i', send_fds))] if send_fds else []
                n = dst.sendmsg([payload], rights)
                if n < len(payload):
                    dst.sendall(payload[n:])
                for fd in send_fds:
                    os.close(fd)
                if side == 'server':
                    pending_fds = []
finally:
    for fd in pending_fds:
        os.close(fd)
    client.close()
    server.close()
    listener.close()
    listen_path.unlink(missing_ok=True)
