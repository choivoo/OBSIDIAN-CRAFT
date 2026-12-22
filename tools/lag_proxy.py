"""TCP proxy that delays traffic: python3 tools/lag_proxy.py LISTEN_PORT TARGET_PORT DELAY_MS JITTER_MS"""
import asyncio, random, sys
LP, TP, D, J = map(int, sys.argv[1:5])
async def pump(r, w):
    q = asyncio.Queue(); loop = asyncio.get_running_loop()
    async def out():
        while True:
            t, d = await q.get()
            await asyncio.sleep(max(0, t-loop.time()))
            if d is None: w.close(); return
            w.write(d); await w.drain()
    task = asyncio.create_task(out()); last = 0
    while True:
        try: d = await r.read(65536)
        except OSError: d = b""
        last = max(last, loop.time()+(D+random.uniform(-J, J))/1000)      # order is preserved, like TCP
        q.put_nowait((last, d or None))
        if not d: break
    try: await task
    except OSError: pass
async def conn(r, w):
    try: r2, w2 = await asyncio.open_connection("127.0.0.1", TP)
    except OSError: w.close(); return
    await asyncio.gather(pump(r, w2), pump(r2, w))
async def main():
    async with await asyncio.start_server(conn, "127.0.0.1", LP) as s: await s.serve_forever()
asyncio.run(main())
