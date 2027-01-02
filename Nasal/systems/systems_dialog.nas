# F-35B Pro system control dialog (Startup / STOVL / Weapons / Displays / Failures).
# Needed because FlightGear 2024.1's classic PUI menubar does not render nested submenus.
# GPL v2+ - Projeto Valhalla, 2027.

var _systems_dlg = gui.Dialog.new("/sim/gui/dialogs/f35-systems/dialog",
                                  "Aircraft/F-35B-Pro/gui/dialogs/f35-systems.xml",
                                  "f35-systems");
_systems_dlg.load();

var open_systems_dialog = func {
    _systems_dlg.open();
};
