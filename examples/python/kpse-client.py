#!/usr/bin/env python3
import subprocess
import json
import threading
import logging
from typing import Any

logger = logging.getLogger(__name__)


class Rpc:
    def __init__(
        self,
        progname: str,
        server: str | list[str] | None = None,
        debug: bool = False,
    ):
        self._id = 0
        self._debug = debug
        self._lock = threading.Lock()

        if server is None:
            server_args = ["kpse-server"]
        elif isinstance(server, str):
            server_args = [server]
        elif isinstance(server, list):
            server_args = server
        else:
            raise TypeError("server must be str or list")

        if progname is not None:
            server_args += ["-progname", progname]

        self._server = subprocess.Popen(
            server_args,
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=None,
            text=False,
        )

    def close(self):
        if self._server.poll() is None:
            assert self._server.stdin is not None
            self._server.stdin.close()
            self._server.wait()

    def __enter__(self):
        return self

    def __exit__(self, *args):
        self.close()

    def request(self, method: str, params: Any = None):
        request = {
            "jsonrpc": "2.0",
            "method": method,
        }
        if params is not None:
            request["params"] = params

        with self._lock:
            if self._server.poll() is not None:
                raise RuntimeError("kpse-server terminated")

            self._id += 1
            request_id = str(self._id)
            request["id"] = request_id

            send_line = json.dumps(request, ensure_ascii=False)

            if self._debug:
                logger.debug(f"--> {send_line}")

            assert self._server.stdin is not None
            self._server.stdin.write((send_line + "\n").encode("utf-8"))
            self._server.stdin.flush()

            assert self._server.stdout is not None
            recv_line = self._server.stdout.readline()

            if self._debug:
                logger.debug(f"<-- {recv_line}")
        # end self._lock

        if not recv_line:
            raise RuntimeError("No response from server")

        response = json.loads(recv_line)

        if response.get("id") != request_id:
            raise RuntimeError("JSON-RPC ID mismatch")

        if "error" in response:
            error = response["error"]
            raise RuntimeError(f"JSON-RPC error {error['code']}: {error['message']}")

        return response["result"]


class KpseClient:
    def __init__(
        self,
        progname: str,
        server: str | list[str] | None = None,
        debug: bool = False,
    ):
        self._rpc = Rpc(progname, server, debug=debug)

        if self._rpc.request("ping") != "pong":
            RuntimeError("kpse-server not work")

    def close(self):
        self._rpc.close()

    def __enter__(self):
        return self

    def __exit__(self, *args):
        self.close()

    def find_file(
        self,
        filename: str,
        ftype: str | None = None,
        /,
        mustexist: bool | None = None,
        dpi: int | None = None,
    ) -> str | None:
        params: dict[str, Any] = {
            "filename": filename,
        }
        if ftype is not None:
            params["ftype"] = ftype
        if mustexist is not None:
            params["mustexist"] = mustexist
        if dpi is not None:
            params["dpi"] = dpi

        result = self._rpc.request("find_file", params)

        if not isinstance(result, str | None):
            raise TypeError("unexpected result type")

        return result

    def lookup(
        self,
        filename: str,
        /,
        debug: int | None = None,
        format: str | None = None,
        dpi: int | None = None,
        path: str | None = None,
        all: bool | None = None,
        mustexist: bool | None = None,
        mktexpk: bool | None = None,
        mktextex: bool | None = None,
        mktexmf: bool | None = None,
        mktextfm: bool | None = None,
        subdir: str | list[str] | None = None,
    ) -> list[str]:
        options: dict[str, Any] = {}
        if debug is not None:
            options["debug"] = debug
        if format is not None:
            options["format"] = format
        if dpi is not None:
            options["dpi"] = dpi
        if path is not None:
            options["path"] = path
        if all is not None:
            options["all"] = all
        if mustexist is not None:
            options["mustexist"] = mustexist
        if mktexpk is not None:
            options["mktexpk"] = mktexpk
        if mktextex is not None:
            options["mktextex"] = mktextex
        if mktexmf is not None:
            options["mktexmf"] = mktexmf
        if mktextfm is not None:
            options["mktextfm"] = mktextfm
        if subdir is not None:
            options["subdir"] = subdir

        params: dict[str, Any] = {
            "filename": filename,
            "options": options,
        }

        result = self._rpc.request("lookup", params)

        if not isinstance(result, list):
            raise TypeError("unexpected result type")

        import builtins

        if not builtins.all(isinstance(item, str) for item in result):
            raise TypeError("unexpected result type")

        return result

    def readable_file(self, name: str) -> str | None:
        params: dict[str, Any] = {
            "name": name,
        }
        result = self._rpc.request("readable_file", params)

        if not isinstance(result, str | None):
            raise TypeError("unexpected result type")

        return result

    def expand_path(self, s: str) -> str:
        result = self._rpc.request("expand_path", s)

        if not isinstance(result, str):
            raise TypeError("unexpected result type")

        return result

    def expand_var(self, s: str) -> str:
        result = self._rpc.request("expand_var", s)

        if not isinstance(result, str):
            raise TypeError("unexpected result type")

        return result

    def expand_braces(self, s: str) -> str:
        result = self._rpc.request("expand_braces", s)

        if not isinstance(result, str):
            raise TypeError("unexpected result type")

        return result

    def in_name_ok(self, fname: str) -> bool:
        params: dict[str, Any] = {
            "fname": fname,
        }
        result = self._rpc.request("in_name_ok", params)

        if not isinstance(result, bool):
            raise TypeError("unexpected result type")

        return result

    def in_name_ok_silent_extended(self, fname: str) -> bool:
        params: dict[str, Any] = {
            "fname": fname,
        }
        result = self._rpc.request("in_name_ok_silent_extended", params)

        if not isinstance(result, bool):
            raise TypeError("unexpected result type")

        return result

    def out_name_ok(self, fname: str) -> bool:
        params: dict[str, Any] = {
            "fname": fname,
        }
        result = self._rpc.request("out_name_ok", params)

        if not isinstance(result, bool):
            raise TypeError("unexpected result type")

        return result

    def out_name_ok_silent_extended(self, fname: str) -> bool:
        params: dict[str, Any] = {
            "fname": fname,
        }
        result = self._rpc.request("out_name_ok_silent_extended", params)

        if not isinstance(result, bool):
            raise TypeError("unexpected result type")

        return result

    def show_path(self, ftype: str) -> str:
        params: dict[str, Any] = {
            "ftype": ftype,
        }
        result = self._rpc.request("show_path", params)

        if not isinstance(result, str):
            raise TypeError("unexpected result type")

        return result

    def var_value(self, s: str) -> str | None:
        result = self._rpc.request("var_value", s)

        if not isinstance(result, str | None):
            raise TypeError("unexpected result type")

        return result

    def version(self) -> str:
        result = self._rpc.request("version")

        if not isinstance(result, str):
            raise TypeError("unexpected result type")

        return result


########################################################################
# TEST


def main():
    import time

    logging.basicConfig(format="%(levelname)s: %(message)s", level=logging.DEBUG)

    print("=== TEST 1 ===")
    with KpseClient(
        "kpsewhich", server=["texlua", "./kpse-server.lua"], debug=True
    ) as kpse:
        print(kpse.find_file("article.cls"))
        print(kpse.find_file("cmr10.tfm"))
        print(kpse.find_file("cmr10.tfm", "tfm"))
        print(kpse.find_file("cmr10", "tfm"))
        print(kpse.lookup("article.cls", all=True))

    print("=== TEST 2: progname=uplatex-dev ===")
    with KpseClient("uplatex-dev", server=["texlua", "./kpse-server.lua"]) as kpse:
        print(kpse.find_file("article.cls"))
        print(kpse.lookup("article.cls", all=True))

    fonts = []
    for u in ["", "u"]:
        for b in ["", "b"]:
            for z in ["", "z"]:
                for v in ["", "-v"]:
                    fonts.append(f"{u}{b}{z}jlreq{v}")
    for u in ["", "up"]:
        for e, n in [
            ("nml", ""),
            ("nml", "n"),
            ("exp", ""),
            ("exp", "n"),
            ("ruby", ""),
        ]:
            for f in ["minl", "minr", "minb", "gothr", "gothb", "gotheb", "mgothr"]:
                for v in ["-h", "-v"]:
                    fonts.append(f"{u}{e}{f}{n}{v}")

    print("=== PERF 1: kpse-server ===")
    result1 = []
    start = time.perf_counter()
    with KpseClient("kpsewhich", server=["texlua", "./kpse-server.lua"]) as kpse:
        for font in fonts:
            result1.append(kpse.find_file(f"{font}", "tfm"))
            result1.append(kpse.find_file(f"{font}", "vf"))
    elapsed = time.perf_counter() - start
    print(f"elapsed: {elapsed} [s]")
    found = sum(1 for x in result1 if x is not None)
    total = len(result1)
    print(f"found: {found}/{total}")

    print("=== PERF 2: run_kpsewhich ===")
    result2 = []
    start = time.perf_counter()
    for font in fonts:
        result2.append(run_kpsewhich(f"{font}", "tfm"))
        result2.append(run_kpsewhich(f"{font}", "vf"))
    elapsed = time.perf_counter() - start
    print(f"elapsed: {elapsed} [s]")
    found = sum(1 for x in result2 if x is not None)
    total = len(result2)
    print(f"found: {found}/{total}")

    print("=== COMP ===")
    print(result1 == result2)


def run_kpsewhich(name, format=None):
    if format is None:
        args = ["kpsewhich", name]
    else:
        args = ["kpsewhich", "-format", format, name]

    result = subprocess.run(
        args,
        stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,
        text=True,
    )
    result = result.stdout.splitlines()
    return result[0] if 0 < len(result) else None


if __name__ == "__main__":
    main()
