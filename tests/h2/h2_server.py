#!/usr/bin/env python3
"""HTTP/2 fixture for run_h2_client_test.sh: TLS + ALPN h2 over hyper-h2, an independent implementation that also
checks the CLIENT: a frame it calls a protocol error is written to ERRLOG, and the test fails on it.

  h2_server.py PORT CERT KEY ERRLOG

Bodies are pattern(n) (test_h2_client.c knows the same formula). Paths: /ok /empty /missing /big (5 MB, so several
windows) /slow (5 pieces, 0.1 s apart) /chop (one byte per TLS record) /padded /early (103 first) /trailers
/bighead (a head over 16 KB: CONTINUATION) /pings /goaway (polite GOAWAY, then the body) /noroom (our stream is left
out) /reset /h11 (RST_STREAM HTTP_1_1_REQUIRED) /cut (closed in mid-body) /mux (sends the start of the page, then
NOTHING until six more requests, /sub/BYTES, have come in on the same connection; then all seven in turns: a client
that asks for them one after the other never gets an answer)."""
import socket, ssl, sys, threading, time
import h2.config, h2.connection, h2.errors, h2.events, h2.exceptions


def pattern(n):
    return bytes((i * 31 + i // 251) & 255 for i in range(n))


class Conn:
    def __init__(self, sock, errlog):
        self.s, self.errlog = sock, errlog
        self.c = h2.connection.H2Connection(h2.config.H2Configuration(client_side=False, header_encoding="utf-8"))
        self.request = None
        self.subs = []
        self.chop = False
        self.pings = 0

    def flush(self):
        d = self.c.data_to_send()
        if self.chop:
            for i in range(len(d)):
                self.s.sendall(d[i:i + 1])
        else:
            self.s.sendall(d)

    def read(self):
        d = self.s.recv(65536)
        if not d:
            return False
        for e in self.c.receive_data(d):
            if isinstance(e, h2.events.RequestReceived):
                if self.request is None:
                    self.request = (e.stream_id, dict(e.headers))
                else:
                    self.subs.append((e.stream_id, dict(e.headers)[":path"]))
            elif isinstance(e, h2.events.PingAckReceived):
                self.pings += 1
            elif isinstance(e, h2.events.ConnectionTerminated) and e.error_code != 0:
                raise RuntimeError("client GOAWAY %r" % e.error_code)
        self.flush()
        return True

    def body(self, sid, data, end=True, pad=None):
        """all of data, waiting for the client's WINDOW_UPDATEs whenever the window is used up"""
        o = 0
        while o < len(data):
            n = min(self.c.local_flow_control_window(sid) - (0 if pad is None else pad + 1), 16000, len(data) - o)
            if n <= 0:
                if not self.read():
                    raise RuntimeError("client left with %d bytes unsent" % (len(data) - o))
                continue
            self.c.send_data(sid, data[o:o + n], pad_length=pad)
            self.flush()
            o += n
        if end:
            self.c.end_stream(sid)
            self.flush()

    def serve(self):
        self.c.initiate_connection()
        self.flush()
        while self.request is None:
            if not self.read():
                return
        sid, h = self.request
        want = {":method": "GET", ":scheme": "https", ":authority": "localhost", "user-agent": "UA/1", "accept": "*/*"}
        for k, v in want.items():
            if h.get(k) != v:
                raise RuntimeError("request header %s = %r" % (k, h.get(k)))
        path = h[":path"]
        head = [(":status", "200"), ("content-type", "text/html"), ("x-path", path)]
        if path == "/ok":
            self.c.send_headers(sid, head); self.body(sid, pattern(1000))
        elif path == "/empty":
            self.c.send_headers(sid, [(":status", "204")], end_stream=True); self.flush()
        elif path == "/missing":
            self.c.send_headers(sid, [(":status", "404")]); self.body(sid, pattern(9))
        elif path == "/big":
            self.c.send_headers(sid, head); self.body(sid, pattern(5000000))
        elif path == "/slow":
            self.c.send_headers(sid, head); d = pattern(500)
            for i in range(5):
                self.body(sid, d[i * 100:i * 100 + 100], end=(i == 4)); time.sleep(0.1)
        elif path == "/chop":
            self.chop = True
            self.c.send_headers(sid, head); self.body(sid, pattern(700))
        elif path == "/padded":
            self.c.send_headers(sid, head); self.body(sid, pattern(3000000), pad=200)
        elif path == "/early":
            self.c.send_headers(sid, [(":status", "103"), ("link", "</a.css>; rel=preload")])
            self.c.send_headers(sid, head); self.body(sid, pattern(50))
        elif path == "/trailers":
            self.c.send_headers(sid, head); self.body(sid, pattern(60), end=False)
            self.c.send_headers(sid, [("x-sum", "1")], end_stream=True); self.flush()
        elif path == "/bighead":
            self.c.send_headers(sid, head + [("x-%d" % i, "~" * 900) for i in range(20)]); self.body(sid, pattern(70))
        elif path == "/pings":
            for i in range(500):
                self.c.ping(i.to_bytes(8, "big"))
            self.flush()
            while self.pings < 500:
                if not self.read():
                    raise RuntimeError("only %d of 500 pings answered" % self.pings)
            self.c.send_headers(sid, head); self.body(sid, pattern(80))
        elif path == "/goaway":
            self.s.sendall(bytes([0, 0, 8, 7, 0, 0, 0, 0, 0, 0x7F, 255, 255, 255, 0, 0, 0, 0]))
            self.c.send_headers(sid, head); self.body(sid, pattern(90))
        elif path == "/noroom":
            self.s.sendall(bytes([0, 0, 8, 7, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 7]))
        elif path == "/reset":
            self.c.send_headers(sid, head); self.body(sid, pattern(100), end=False)
            self.c.reset_stream(sid, h2.errors.ErrorCodes.INTERNAL_ERROR); self.flush()
        elif path == "/h11":
            self.c.reset_stream(sid, h2.errors.ErrorCodes.HTTP_1_1_REQUIRED); self.flush()
        elif path == "/mux":
            self.c.send_headers(sid, head); self.body(sid, pattern(100), end=False)
            while len(self.subs) < 6:
                if not self.read():
                    raise RuntimeError("only %d of 6 sub-requests came" % len(self.subs))
            left = {sid: pattern(300000)}
            for i, p in self.subs:
                left[i] = pattern(int(p.split("/")[2]))
                self.c.send_headers(i, head)
            while left:
                moved = False
                for i in list(left):
                    n = min(self.c.local_flow_control_window(i), 1000 + 37 * i, len(left[i]))
                    if n > 0:
                        self.c.send_data(i, left[i][:n], end_stream=(n == len(left[i])))
                        left[i] = left[i][n:]
                        moved = True
                    if not left[i]:
                        del left[i]
                self.flush()
                if not moved and not self.read():
                    raise RuntimeError("client left with streams unfinished")
        elif path == "/cut":
            self.c.send_headers(sid, head); self.body(sid, pattern(100), end=False)
            self.s.unwrap()
            return
        self.s.settimeout(3)
        if path != "/mux":
            self.subs = []
        while self.read():
            while path != "/mux" and self.subs:  # another page on the same connection
                i, p = self.subs.pop(0)
                self.c.send_headers(i, [(":status", "200"), ("x-path", p)])
                self.body(i, pattern(int(p.split("/")[2])))


def one(sock, ctx, errlog):
    c = None
    try:
        c = Conn(ctx.wrap_socket(sock, server_side=True), errlog)
        c.serve()
    except (OSError, ssl.SSLError):
        pass
    except Exception as e:  # the client did something this server does not accept
        with open(errlog, "a") as f:
            f.write("%s: %s: %s\n" % (c.request[1].get(":path") if c and c.request else "?", type(e).__name__, e))
    finally:
        try:
            (c.s if c else sock).close()
        except OSError:
            pass


def main():
    port, cert, key, errlog = int(sys.argv[1]), sys.argv[2], sys.argv[3], sys.argv[4]
    ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    ctx.load_cert_chain(cert, key)
    ctx.set_alpn_protocols(["h2"])
    ls = socket.create_server(("127.0.0.1", port))
    while True:
        s, _ = ls.accept()
        threading.Thread(target=one, args=(s, ctx, errlog), daemon=True).start()


if __name__ == "__main__":
    main()
