"""Run GVfs authentication as the desktop user. GTK handles the credentials."""
import sys
import gi
gi.require_version('Gtk', '4.0')
from gi.repository import Gio, GLib, Gtk

Gtk.init()
loop = GLib.MainLoop()
location = Gio.File.new_for_uri(sys.argv[1])
operation = Gtk.MountOperation.new(None)
failed = False


def mounted(file, result):
    global failed
    try:
        file.mount_enclosing_volume_finish(result)
    except GLib.Error as exc:
        if not exc.matches(Gio.io_error_quark(), Gio.IOErrorEnum.ALREADY_MOUNTED):
            failed = True
            print(exc.message, file=sys.stderr)
    loop.quit()


location.mount_enclosing_volume(Gio.MountMountFlags.NONE, operation, None, mounted)
loop.run()
sys.exit(int(failed))
