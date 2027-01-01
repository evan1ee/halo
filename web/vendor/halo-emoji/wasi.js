// The part of WASI the engine uses: a few read-only files under /res, a clock, random bytes and a log.
const OK = 0, BADF = 8, NOENT = 44, NOSYS = 52;
const DIRECTORY = 3, REGULAR = 4;
const ROOT = 3;
export function wasi(files, memory) {
    const open = new Map();
    let next = 4;
    const view = () => new DataView(memory().buffer);
    const bytes = (at, length) => new Uint8Array(memory().buffer, at, length);
    const text = (at, length) => new TextDecoder().decode(bytes(at, length).slice());
    const lookup = (at, length) => {
        const path = text(at, length);
        const data = files.get(path);
        const directory = !data && (path === "." || [...files.keys()].some((name) => name.startsWith(`${path}/`)));
        return { data, directory };
    };
    const stat = (at, type, size) => {
        bytes(at, 64).fill(0);
        view().setUint8(at + 16, type);
        view().setBigUint64(at + 32, BigInt(size), true);
        return OK;
    };
    const read = (file, from, iovs, count, out) => {
        let at = from;
        for (let i = 0; i < count; i++) {
            const to = view().getUint32(iovs + i * 8, true), room = view().getUint32(iovs + i * 8 + 4, true);
            const part = file.data.subarray(at, at + room);
            bytes(to, part.length).set(part);
            at += part.length;
        }
        view().setUint32(out, at - from, true);
        return at - from;
    };
    const calls = {
        args_sizes_get: (count, size) => (view().setUint32(count, 0, true), view().setUint32(size, 0, true), OK),
        args_get: () => OK,
        environ_sizes_get: (count, size) => (view().setUint32(count, 0, true), view().setUint32(size, 0, true), OK),
        environ_get: () => OK,
        clock_time_get: (_id, _precision, out) => (view().setBigUint64(out, BigInt(Math.round((performance.timeOrigin + performance.now()) * 1e6)), true), OK),
        random_get: (at, length) => (crypto.getRandomValues(bytes(at, length)), OK),
        proc_exit: (code) => { throw new Error(`engine exited with ${code}`); },
        fd_prestat_get: (fd, out) => {
            if (fd !== ROOT)
                return BADF;
            view().setUint32(out, 0, true);
            view().setUint32(out + 4, 4, true);
            return OK;
        },
        fd_prestat_dir_name: (_fd, at, length) => (bytes(at, length).set(new TextEncoder().encode("/res").subarray(0, length)), OK),
        fd_fdstat_get: (fd, out) => {
            bytes(out, 24).fill(0);
            view().setUint8(out, fd === ROOT ? DIRECTORY : REGULAR);
            view().setBigUint64(out + 8, 0xffffffffn, true);
            view().setBigUint64(out + 16, 0xffffffffn, true);
            return OK;
        },
        fd_fdstat_set_flags: () => OK,
        path_open: (_dir, _follow, at, length, _o, _r, _i, _f, out) => {
            const found = lookup(at, length);
            if (!found.data)
                return NOENT;
            open.set(next, { data: found.data, at: 0 });
            view().setUint32(out, next++, true);
            return OK;
        },
        path_filestat_get: (_dir, _flags, at, length, out) => {
            const found = lookup(at, length);
            if (found.data)
                return stat(out, REGULAR, found.data.length);
            return found.directory ? stat(out, DIRECTORY, 0) : NOENT;
        },
        fd_filestat_get: (fd, out) => {
            const file = open.get(fd);
            return file ? stat(out, REGULAR, file.data.length) : BADF;
        },
        fd_read: (fd, iovs, count, out) => {
            const file = open.get(fd);
            if (!file)
                return BADF;
            file.at += read(file, file.at, iovs, count, out);
            return OK;
        },
        fd_pread: (fd, iovs, count, offset, out) => {
            const file = open.get(fd);
            if (!file)
                return BADF;
            read(file, Number(offset), iovs, count, out);
            return OK;
        },
        fd_seek: (fd, offset, whence, out) => {
            const file = open.get(fd);
            if (!file)
                return BADF;
            file.at = [0, file.at, file.data.length][whence] + Number(offset);
            view().setBigUint64(out, BigInt(file.at), true);
            return OK;
        },
        fd_close: (fd) => (open.delete(fd) ? OK : BADF),
        fd_write: (_fd, iovs, count, out) => {
            let written = 0, line = "";
            for (let i = 0; i < count; i++) {
                const at = view().getUint32(iovs + i * 8, true), length = view().getUint32(iovs + i * 8 + 4, true);
                line += text(at, length);
                written += length;
            }
            if (line.trim())
                console.warn(line);
            view().setUint32(out, written, true);
            return OK;
        },
    };
    return new Proxy(calls, { get: (all, name) => all[name] ?? (() => NOSYS), has: () => true });
}
