import 'package:duo_ui/duo_ui.dart' show FLucideIcons;
import 'package:flutter/widgets.dart' show IconData;

/// The icons of the app's own things and of what is done to them. Every screen takes them from here,
/// so an icon changed here changes everywhere (internal 1839). An icon only one place uses stays there.
abstract final class AppIcons {
  // What a vault holds.
  static const IconData folder = FLucideIcons.folder;
  static const IconData note = FLucideIcons.fileText;
  static const IconData canvas = FLucideIcons.layoutDashboard;
  static const IconData paper = FLucideIcons.scrollText;
  static const IconData flashcards = FLucideIcons.galleryVerticalEnd;
  static const IconData kanban = FLucideIcons.squareKanban;
  static const IconData drawing = FLucideIcons.penTool;
  static const IconData picture = FLucideIcons.image;
  static const IconData pdf = FLucideIcons.fileType;
  static const IconData audio = FLucideIcons.fileAudio;
  static const IconData video = FLucideIcons.fileVideo;
  static const IconData file = FLucideIcons.file;
  static const IconData tag = FLucideIcons.hash;

  // The places in the app.
  static const IconData vault = FLucideIcons.cat;
  static const IconData home = FLucideIcons.house;
  static const IconData notes = FLucideIcons.notebookText;
  static const IconData todo = FLucideIcons.circleCheckBig;
  static const IconData calendar = FLucideIcons.calendar;
  static const IconData trash = FLucideIcons.trash2;
  static const IconData settings = FLucideIcons.settings;

  /// The settings of one thing (a canvas, a chart), not the app's.
  static const IconData options = FLucideIcons.slidersHorizontal;
  static const IconData sidebar = FLucideIcons.panelLeft;
  static const IconData sidePanel = FLucideIcons.panelRight;

  // What an event and a to-do have.
  static const IconData place = FLucideIcons.mapPin;
  static const IconData link = FLucideIcons.link;
  static const IconData meeting = FLucideIcons.video;
  static const IconData day = FLucideIcons.calendar;
  static const IconData time = FLucideIcons.clock;
  static const IconData reminder = FLucideIcons.bell;
  static const IconData urgency = FLucideIcons.circleAlert;
  static const IconData repeats = FLucideIcons.repeat;
  static const IconData flag = FLucideIcons.flag;
  static const IconData words = FLucideIcons.text;

  // What is done.
  static const IconData add = FLucideIcons.plus;
  static const IconData edit = FLucideIcons.pencil;
  static const IconData rename = FLucideIcons.pencil;
  static const IconData delete = FLucideIcons.trash2;
  static const IconData moveTo = FLucideIcons.folderInput;
  static const IconData pin = FLucideIcons.pin;
  static const IconData unpin = FLucideIcons.pinOff;
  static const IconData duplicate = FLucideIcons.copy;
  static const IconData copy = FLucideIcons.copy;
  static const IconData cut = FLucideIcons.scissors;
  static const IconData paste = FLucideIcons.clipboardPaste;
  static const IconData share = FLucideIcons.share;
  static const IconData history = FLucideIcons.history;
  static const IconData search = FLucideIcons.search;
  static const IconData info = FLucideIcons.info;
  static const IconData color = FLucideIcons.palette;
  static const IconData more = FLucideIcons.ellipsis;
  static const IconData close = FLucideIcons.x;
  static const IconData undo = FLucideIcons.undo2;
  static const IconData redo = FLucideIcons.redo2;
  static const IconData write = FLucideIcons.pen;
  static const IconData sync = FLucideIcons.refreshCw;
  static const IconData open = FLucideIcons.arrowUpRight;
  static const IconData openInApp = FLucideIcons.squareArrowOutUpRight;

  /// Shows what is hidden, and hides it again: the eye is what a tap does.
  static const IconData show = FLucideIcons.eye;
  static const IconData hide = FLucideIcons.eyeOff;

  // How a row or a notice stands.
  static const IconData warning = FLucideIcons.triangleAlert;
  static const IconData encrypted = FLucideIcons.lock;
}
