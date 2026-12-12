#!/bin/sh
# neovim.sh - Phase 11 gate, run in the guest by test-neovim.sh: neovim
# from the ports (ports/neovim.sh, PUC Lua 5.1, libuv with the MINIX
# platform).
#   scripted  (headless) version/Lua engine, Ex substitute + write, Lua
#             with vim.uv: filesystem requests (libuv's threadpool),
#             a worker running while the loop ticks (kernel threads),
#             timers, vim.system() (spawn + pipes),
#             a pty job (forkpty), tree-sitter parsers (dlopen'ed .so),
#             filetype detection, help tags, UTF-8
#   terminal  (unless NOTERM=1) Hyprland; SUPER+Return opens
#             "foot nvim --clean vt.c" (the TUI client + its embedded
#             server); the harness types  G o // ok <Esc>  (typetext),
#             takes a screendump (shot), types  :wq <Return>  (typequit):
#             the file must have the new line, nvim and foot must be gone.
# Prints NVIM-OK.
unset LD_LIBRARY_PATH
ulimit -c 0
PATH=/usr/pkg/bin:$PATH; export PATH
W=/tmp/nvimwork; rm -rf $W; mkdir -p $W; cd $W
export HOME=$W/home XDG_STATE_HOME=$W/state XDG_DATA_HOME=$W/data
mkdir -p $HOME
fails=0
ok() { echo "NVIM: ok   $1"; }
bad() { echo "NVIM: FAIL $1"; fails=$((fails+1)); }
is() { if [ "$2" = "$3" ]; then ok "$1: $2"; else bad "$1: got '$2', want '$3'"; fi; }
N="nvim --clean -n"
# run a Lua file headless (nvim -l), stdout+stderr in <name>.out; nvim's
# print() separates its arguments with spaces
lua() {	# <name> <lua code>
	printf '%s\n' "$2" > $1.lua
	nvim --clean -l $1.lua > $1.out 2>&1
	echo "lua $1: rc=$?" >> $1.rc
}

echo "== scripted"
nvim --version > ver.txt 2>&1 || bad "nvim --version"
head -3 ver.txt
is "version" "$(head -1 ver.txt)" "NVIM v0.13.0"
printf 'one\ntwo\nthree\n' > a.txt
$N -es -c '%s/t\(\w\)/T\1/' -c 'wq' a.txt
is "Ex substitute + write" "$(tr '\n' ' ' < a.txt)" "one Two Three "
lua engine 'print(_VERSION, jit and "jit" or "nojit", 6*7, vim.uv.version_string())'
is "Lua engine, vim.uv" "$(cat engine.out)" "Lua 5.1 nojit 42 1.53.0"
lua fsreq '
local done = {}
vim.uv.fs_stat("a.txt", function(err, st) done.stat = (st and st.size) or err end)
vim.uv.fs_open("w.txt", "w", 420, function(err, fd)
  vim.uv.fs_write(fd, "written\n", -1, function()
    vim.uv.fs_close(fd, function() done.write = true end)
  end)
end)
local t0 = vim.uv.now()
vim.wait(5000, function() return done.stat ~= nil and done.write end, 10)
print(done.stat, done.write, vim.uv.now() - t0 < 5000)'
is "vim.uv fs requests (threadpool)" "$(cat fsreq.out)" "14 true true"
is "file written by fs requests" "$(cat w.txt)" "written"
# A threadpool worker computes while the loop keeps running timers: only
# real (kernel) threads can do both; inline or cooperative work cannot.
lua work '
local ticks, during, result = 0, nil, nil
local t = vim.uv.new_timer()
t:start(10, 10, function() ticks = ticks + 1 end)
local w = vim.uv.new_work(function(n)
  local s = 0
  for i = 1, n do s = s + i % 7 end
  return s
end, function(s) result = s; during = ticks end)
w:queue(200000000)
vim.wait(60000, function() return result ~= nil end, 10)
t:stop()
print(result, during ~= nil and during > 3)'
is "threadpool worker runs alongside the loop" "$(cat work.out)" "599999998 true"
lua timer '
local n = 0
local t = vim.uv.new_timer()
t:start(20, 20, function() n = n + 1; if n == 5 then t:stop() end end)
local t0 = vim.uv.hrtime()
vim.wait(3000, function() return n == 5 end, 5)
local ms = (vim.uv.hrtime() - t0) / 1e6
print(n, ms >= 90 and ms < 2000)'
is "repeating timer" "$(cat timer.out)" "5 true"
lua system '
local r = vim.system({"sh", "-c", "echo out; echo err >&2; exit 3"}, {text = true}):wait(10000)
io.write(r.code, " ", r.stdout, r.stderr)'
is "vim.system (spawn, pipes, exit code)" "$(tr '\n' ' ' < system.out)" "3 out err "
lua pty '
local got = ""
local id = vim.fn.jobstart({"sh", "-c", "tty >/dev/null && echo ptyok"}, {
  pty = true, on_stdout = function(_, d) got = got .. table.concat(d) end })
local rc = vim.fn.jobwait({id}, 10000)[1]
print(rc, (got:gsub("%s", "")))'
is "pty job (forkpty)" "$(cat pty.out)" "0 ptyok"
lua ts '
local function tree(src, lang)
  return vim.treesitter.get_string_parser(src, lang):parse()[1]:root():sexpr()
end
print(tree("int x;", "c"))
print(tree("local a = 1", "lua"))
print(#vim.api.nvim_get_runtime_file("parser/*.so", true))'
is "tree-sitter C" "$(sed -n 1p ts.out)" "(translation_unit (declaration type: (primitive_type) declarator: (identifier)))"
is "tree-sitter Lua" "$(sed -n 2p ts.out)" "(chunk local_declaration: (variable_declaration (assignment_statement (variable_list name: (identifier)) (expression_list value: (number)))))"
is "parsers on the runtime path" "$(sed -n 3p ts.out)" "8"
printf '#include <stdio.h>\nint main(void) { return 0; }\n' > x.c
lua ft '
vim.cmd("edit x.c")
print(vim.bo.filetype, vim.treesitter.get_parser(0):lang())
vim.cmd("help nvim_buf_set_lines")
print(vim.fn.expand("%:t"), vim.fn.line(".") > 1)
local s = "grüße €"
print(vim.fn.strchars(s), #s)'
is "filetype detection, buffer parser" "$(sed -n 1p ft.out)" "c c"
is "help tags" "$(sed -n 2p ft.out)" "api.txt true"
is "utf-8 (chars bytes)" "$(sed -n 3p ft.out)" "7 11"
for f in *.out; do
	grep -qiE 'error|E[0-9]+:' $f && { echo "== $f"; head -5 $f; }
done

if [ "${NOTERM:-0}" != 1 ]; then
echo "== terminal"
export XDG_RUNTIME_DIR=/tmp/xdg HOME=/tmp/hyprhome
rm -rf $XDG_RUNTIME_DIR $HOME /tmp/hypr; mkdir -m 700 $XDG_RUNTIME_DIR
mkdir -p $HOME/.config/hypr
export LANG=en_US.UTF-8
export WLR_RENDERER_ALLOW_SOFTWARE=1 WLR_DRM_NO_ATOMIC=1 \
	WLR_DRM_NO_MODIFIERS=1 WLR_DRM_DEVICES=/dev/drm0
CONF=$HOME/.config/hypr/hyprland.conf
LOG=/tmp/hyprland.out
FLOG=/tmp/foot.log
cat > $W/vt.c <<'SRC'
#include <stdio.h>

/* edited by neovim in foot under Hyprland on MINIX */
int
main(int argc, char **argv)
{
	const char *who = argc > 1 ? argv[1] : "world";

	printf("hello, %s: %d\n", who, 42);
	return 0;
}
SRC
cat > $CONF <<CFG
monitor=,preferred,auto,1
general {
    gaps_in = 4
    gaps_out = 8
    border_size = 3
    col.active_border = rgba(ffcc00ff)
}
decoration {
    rounding = 0
    blur = false
    drop_shadow = false
}
animations {
    enabled = false
}
misc {
    disable_hyprland_logo = true
    disable_splash_rendering = true
}
bind = SUPER, Return, exec, /usr/pkg/bin/foot /usr/pkg/bin/nvim --clean -n $W/vt.c > $FLOG 2>&1
CFG
stop() {
	kill -$2 $1 2>/dev/null
	n=0
	while kill -0 $1 2>/dev/null && [ $n -lt 10 ]; do sleep 1; n=$((n+1)); done
	kill -0 $1 2>/dev/null && { echo "NVIM: pid $1 ignored SIG$2, killing"; kill -9 $1; }
}
/usr/pkg/bin/Hyprland --i-am-really-stupid -c $CONF > $LOG 2>&1 &
H=$!
sock() { ls $XDG_RUNTIME_DIR 2>/dev/null | grep '^wayland-[0-9]*$' | head -1; }
i=0
while [ -z "$(sock)" ] && [ $i -lt 90 ] && kill -0 $H 2>/dev/null; do
	sleep 1; i=$((i+1))
done
[ -n "$(sock)" ] || { echo "NVIM: no Hyprland socket"; tail -40 $LOG; exit 1; }
sleep 5
SIG=$(ls /tmp/hypr | head -1)
hc() { HYPRLAND_INSTANCE_SIGNATURE=$SIG /usr/pkg/bin/hyprctl "$@"; }
# the TUI client and its "nvim --embed" server
nvpids() { ps -axo pid,command | grep '[/]usr/pkg/bin/nvim' | grep -v foot | awk '{print $1}'; }
echo; echo HARNESS:INPUT:openterm
i=0
while { ! hc clients 2>/dev/null | grep -q 'class: foot' || [ -z "$(nvpids)" ]; } &&
    [ $i -lt 60 ]; do sleep 1; i=$((i+1)); done
hc clients | grep -q 'class: foot' && ok "foot window" || bad "foot window"
[ -n "$(nvpids)" ] && ok "nvim runs in foot" || bad "nvim runs in foot"
ps -axo pid,command | grep '[n]vim'
sleep 8
echo; echo HARNESS:INPUT:typetext; sleep 8
echo; echo HARNESS:INPUT:shot; sleep 4
[ -n "$(nvpids)" ] && ok "nvim still running after typing" || bad "nvim died while typing"
echo; echo HARNESS:INPUT:typequit
i=0
while [ -n "$(nvpids)" ] && [ $i -lt 30 ]; do sleep 1; i=$((i+1)); done
[ -z "$(nvpids)" ] && ok ":wq ended nvim (client and server)" || bad ":wq ended nvim"
is "typed line saved" "$(grep -c '^// ok$' $W/vt.c)" 1
is "line count" "$(wc -l < $W/vt.c | tr -d ' ')" 12
i=0
while hc clients | grep -q 'class: foot' && [ $i -lt 10 ]; do sleep 1; i=$((i+1)); done
hc clients | grep -q 'class: foot' && bad "foot closed with nvim" || ok "foot closed with nvim"
alive=0; kill -0 $H 2>/dev/null && alive=1
is "Hyprland alive" $alive 1
for p in $(nvpids); do stop $p TERM; done
F=$(ps ax | grep '[/]usr/pkg/bin/foot' | awk '{print $1}' | head -1)
[ -n "$F" ] && stop $F TERM
stop $H TERM
echo "== foot log"; grep -v '^$' $FLOG | head -20
echo "== Hyprland log (errors)"; grep -aE 'ERR|CRIT' $LOG | head -10
fi
echo "NVIM: fails=$fails"
[ $fails = 0 ] && echo NVIM-OK
