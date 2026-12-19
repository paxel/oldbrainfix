package io.github.paxel.oldbrainfix

import android.app.Activity
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.view.Gravity
import android.widget.ArrayAdapter
import android.widget.ListView
import android.widget.RemoteViews
import android.widget.TextView
import org.json.JSONObject

/**
 * The home-screen place widget (obf-1329): a small tile with an Area's,
 * a Topic's or a Note's glyph, colour and name; a tap opens it in the
 * app. Which place is picked as the widget is placed, in
 * [PlaceWidgetConfigure], from the list the app hands over whenever it
 * syncs the alarms ([replace]); a place in a locked Area shows only a
 * lock and "Locked", and its tap asks for the fingerprint or PIN in the
 * app before it opens. The widget never reads the log.
 */
class PlaceWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        for (id in ids) manager.updateAppWidget(id, views(context, id))
    }

    override fun onDeleted(context: Context, ids: IntArray) {
        val edit = prefs(context).edit()
        for (id in ids) edit.remove(KEY_PLACE + id)
        edit.apply()
    }

    companion object {
        private const val PREFS = "oldbrainfix_widget"
        private const val KEY_LIST = "places"

        /** Before a widget's id: the id and kind of the place picked for it, nothing else. */
        private const val KEY_PLACE = "place."

        /** Keeps the app's new [list] and shows it on every place widget. */
        fun replace(context: Context, list: JSONObject) {
            prefs(context).edit().putString(KEY_LIST, list.toString()).commit()
            update(context)
        }

        /** Shows every place widget anew; nothing when none is on the home screen. */
        fun update(context: Context) {
            val manager = AppWidgetManager.getInstance(context) ?: return
            val ids = manager.getAppWidgetIds(ComponentName(context, PlaceWidget::class.java))
            for (id in ids) manager.updateAppWidget(id, views(context, id))
        }

        /** The list the app handed over last, or null before the first. */
        fun list(context: Context): PlaceList? = PlaceWidgetPlan.placesOf(Stored.text(prefs(context), KEY_LIST))

        /** Keeps [place] as the one the widget [widget] shows: its id and kind alone. */
        fun keep(context: Context, widget: Int, place: WidgetPlace) {
            val kept = JSONObject().put("id", place.id).put("kind", place.kind)
            prefs(context).edit().putString(KEY_PLACE + widget, kept.toString()).commit()
        }

        private fun keptPlace(context: Context, widget: Int): WidgetPlace? =
            Stored.objectOf(Stored.text(prefs(context), KEY_PLACE + widget)) { WidgetPlace.of(it) }

        /**
         * The tile of the widget [widget]: its place as the list has it
         * now, masked, or gone ([PlaceWidgetPlan.tile]). A tap opens the
         * place in the app, the app alone while none is picked.
         */
        fun views(context: Context, widget: Int): RemoteViews {
            val kept = keptPlace(context, widget)
            val tile = PlaceWidgetPlan.tile(list(context), kept?.id)
            val views = RemoteViews(context.packageName, R.layout.widget_place)
            val card = context.getColor(R.color.agenda_widget_card)
            val text = context.getColor(R.color.agenda_widget_text)
            val (glyph, name, colour, ink) = when (tile) {
                is PlaceTile.Shown -> Look(
                    tile.place.glyph,
                    tile.place.name,
                    tile.place.colour?.let { it or OPAQUE } ?: card,
                    tile.place.ink?.let { it or OPAQUE } ?: text,
                )
                is PlaceTile.Locked -> Look(PlaceWidgetPlan.LOCK, tile.text, card, text)
                is PlaceTile.Gone -> Look(PlaceWidgetPlan.GONE, tile.text, card, text)
            }
            views.setTextViewText(R.id.place_glyph, glyph)
            views.setTextViewText(R.id.place_name, name)
            views.setTextColor(R.id.place_name, ink)
            views.setInt(R.id.place_background, "setColorFilter", colour)
            views.setContentDescription(R.id.place_tile, name)
            val tap = if (kept == null) {
                PendingIntent.getActivity(
                    context, widget, AgendaWidget.openIntent(context),
                    PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
                )
            } else {
                // One per widget: the request code tells them apart.
                PendingIntent.getActivity(
                    context, widget,
                    Intent(context, PlaceTapActivity::class.java)
                        .putExtra(EXTRA_KIND, kept.linkKind)
                        .putExtra(EXTRA_ID, kept.id)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_NO_ANIMATION),
                    PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
                )
            }
            views.setOnClickPendingIntent(R.id.place_tile, tap)
            return views
        }

        /** What a tile shows: its glyph and words, and the colours of its card and words. */
        private data class Look(val glyph: String, val name: String, val colour: Int, val ink: Int)

        private const val OPAQUE = 0xFF000000.toInt()

        /** The kind of link and the place's id in a tile's tap. */
        const val EXTRA_KIND = "oldbrainfix.place.kind"
        const val EXTRA_ID = "oldbrainfix.place.id"

        /** The action [PlaceTapActivity] starts [MainActivity] with. */
        const val ACTION = "io.github.paxel.oldbrainfix.action.PLACE"

        private fun prefs(context: Context) = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
    }
}

/**
 * Where a place widget is set up (obf-1329): the launcher starts it as
 * the widget is placed, and again when it is reconfigured. It lists the
 * Areas, each with its Topics, and the starred Notes, as the app handed
 * them over, those in a locked Area left out; a tap on one keeps it for
 * the widget. Before the app has handed anything over it says to open
 * the app once, and the widget is not placed.
 */
class PlaceWidgetConfigure : Activity() {
    private var widget = AppWidgetManager.INVALID_APPWIDGET_ID

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        widget = intent?.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID)
            ?: AppWidgetManager.INVALID_APPWIDGET_ID
        // Left without a pick, the launcher takes the widget away again.
        setResult(RESULT_CANCELED, Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widget))
        if (widget == AppWidgetManager.INVALID_APPWIDGET_ID) {
            finish()
            return
        }
        setTitle(R.string.place_widget_pick)
        val offered = PlaceWidget.list(this)?.offered.orEmpty()
        if (offered.isEmpty()) {
            val padding = (24 * resources.displayMetrics.density).toInt()
            setContentView(
                TextView(this).apply {
                    setText(R.string.place_widget_none)
                    gravity = Gravity.CENTER
                    setPadding(padding, padding, padding, padding)
                },
            )
            return
        }
        val list = ListView(this)
        list.adapter = ArrayAdapter(this, android.R.layout.simple_list_item_1, offered.map(PlaceWidgetPlan::row))
        list.setOnItemClickListener { _, _, position, _ -> pick(offered[position]) }
        setContentView(list)
    }

    private fun pick(place: WidgetPlace) {
        PlaceWidget.keep(this, widget, place)
        AppWidgetManager.getInstance(this).updateAppWidget(widget, PlaceWidget.views(this, widget))
        setResult(RESULT_OK, Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widget))
        finish()
    }
}

/**
 * Where a place widget's tap lands (obf-1329). No screen of its own: it
 * tells the running [MainActivity], or the one it starts, which place
 * was asked for, in the app's own process, never in an intent, so no
 * other app can open one; as [TallyEntryActivity] does.
 */
class PlaceTapActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (savedInstanceState == null) {
            PlaceWidgetPlan.openedOf(
                intent.getStringExtra(PlaceWidget.EXTRA_KIND),
                intent.getStringExtra(PlaceWidget.EXTRA_ID),
                intent.flags,
            )?.let { (kind, id) ->
                MainActivity.placeAsked(kind, id)
                startActivity(
                    Intent(this, MainActivity::class.java)
                        .setAction(PlaceWidget.ACTION)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
                )
            }
        }
        finish()
    }
}
