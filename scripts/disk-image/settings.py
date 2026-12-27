# How the window of Wholdit.dmg looks. Only needed when that changes, see layout.sh.
import os
here = defines["here"]
format = "UDZO"
files = [defines["app"]]
symlinks = {"Applications": "/Applications"}
icon_locations = {"Wholdit.app": (160, 160), "Applications": (480, 160)}
background = os.path.join(here, "background.tiff")
window_rect = ((240, 240), (640, 420))
default_view = "icon-view"
icon_size = 112
text_size = 13
show_icon_preview = False
include_icon_view_settings = True
arrange_by = None
