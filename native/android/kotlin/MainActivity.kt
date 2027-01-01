package pl.personalassistant.personal_assistant

import android.Manifest
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import androidx.core.app.NotificationManagerCompat
import android.view.WindowManager
import android.widget.RemoteViews
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject

class MainActivity : FlutterFragmentActivity() {
    private var bridge: MethodChannel? = null
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if(intent.action=="pl.personalassistant.OPEN_REMINDER") bridge?.invokeMethod("notificationOpened",null)
    }
    private fun consumeReminder(): String? {
        val current=intent
        if(current.action!="pl.personalassistant.OPEN_REMINDER") return null
        val id=current.getStringExtra("pa_entry_id")
        current.removeExtra("pa_entry_id")
        return id?.takeIf{Regex("^([0-9a-f]{32}|[0-9a-f]{64})$").matches(it)}
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        // Start protected until Dart has loaded settings.
        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        super.onCreate(savedInstanceState)
    }
    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if(requestCode==204) NativeData.scheduleAll(this,true)
    }
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        bridge = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "pl.personalassistant/device")
        bridge!!.setMethodCallHandler { call, result ->
                try {
                    when(call.method) {
                        "update" -> {
                            val args = call.arguments as Map<*, *>
                            val secure = args["secure"] == true
                            if(secure) window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                            else window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                            val widget = JSONObject(args["widget"] as Map<*, *>)
                            val alarms = JSONArray(args["alarms"] as List<*>)
                            val occurrences=JSONArray(args["occurrences"] as? List<*> ?: args["alarms"] as List<*>)
                            NativeData.update(this, widget, alarms, occurrences, args["force"] == true)
                            result.success(null)
                        }
                        "permission" -> {
                            if(Build.VERSION.SDK_INT >= 33 && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
                                requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 204)
                            }
                            result.success(null)
                        }
                        "diagnostics" -> result.success(NativeData.diagnostics(this))
                        "testNotification" -> result.success(NativeData.testNotification(this,call.argument<Boolean>("silent")==true))
                        "updateInfo" -> result.success(UpdateBridge.info(this))
                        "updateWifi" -> result.success(UpdateBridge.wifi(this))
                        "updateCanInstall" -> result.success(UpdateBridge.canInstall(this))
                        "updatePermission" -> { UpdateBridge.permission(this); result.success(null) }
                        "updateInstall" -> UpdateBridge.install(this,call.arguments as Map<*,*>,result)
                        "updateNotice" -> result.success(UpdateBridge.notice(this,call.argument<String>("version") ?: ""))
                        "scanPrepare" -> ScanBridge.transform(this,call.arguments as Map<*,*>,true,result)
                        "scanTransform" -> ScanBridge.transform(this,call.arguments as Map<*,*>,false,result)
                        "scanRecognize" -> ScanBridge.recognize(this,call.arguments as Map<*,*>,result)
                        "consumeReminder" -> result.success(consumeReminder())
                        "refreshWidget" -> { AgendaWidget.refresh(this);result.success(null) }
                        else -> result.notImplemented()
                    }
                } catch (_: Exception) { result.error("device", "Funkcja urządzenia jest niedostępna.", null) }
            }
    }
}
object NativeData {
    fun prefs(c: Context) = c.getSharedPreferences("pa_native",Context.MODE_PRIVATE)
    fun arr(c:Context) = JSONArray(prefs(c).getString("alarms","[]") ?: "[]")
    fun open(c:Context,id:String?=null):PendingIntent {
        val launch=Intent(c,MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        if(id!=null) {
            launch.action="pl.personalassistant.OPEN_REMINDER"
            launch.data=Uri.parse("pa-open://record/$id")
            launch.putExtra("pa_entry_id",id)
        }
        return PendingIntent.getActivity(c,0,launch,PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
    }
    fun intent(c:Context,id:String,flags:Int):PendingIntent?{
        val intent=Intent(c,AlarmReceiver::class.java).setAction("pl.personalassistant.ALARM").setData(Uri.parse("pa-alarm://record/$id"))
        return PendingIntent.getBroadcast(c,0,intent,PendingIntent.FLAG_IMMUTABLE or flags)
    }
    fun cancel(c:Context,id:String){
        val manager=c.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        intent(c,id,PendingIntent.FLAG_NO_CREATE)?.let{manager.cancel(it);it.cancel()}
    }
    fun logicalTime(a:JSONObject)=a.optLong("logicalWhen",a.getLong("when"))
    fun signature(a:JSONObject)="${a.getString("id")}:${logicalTime(a)}"
    fun update(c:Context, widget:JSONObject, alarms:JSONArray, occurrences:JSONArray, force:Boolean=false){
        val before=arr(c); val old=mutableMapOf<String,JSONObject>();for(i in 0 until before.length()){val a=before.getJSONObject(i);old[a.getString("id")]=a}
        val active=mutableSetOf<String>()
        val delivered=prefs(c).getStringSet("delivered",emptySet())?.toMutableSet()?:mutableSetOf()
        val signatures=mutableSetOf<String>()
        for(i in 0 until occurrences.length())signatures.add(signature(occurrences.getJSONObject(i)))
        for(i in 0 until alarms.length()){
            val a=alarms.getJSONObject(i);val id=a.getString("id");active.add(id)
            val prior=old[id]
            if(prior!=null && prior.getLong("when")!=a.getLong("when")) cancel(c,id)
            if(prior!=null && prior.toString()!=a.toString()) (c.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager).cancel(id,0)
        }
        // Replace contents before scheduling, so receivers only inspect the latest privacy setting.
        prefs(c).edit().putString("widget",widget.toString()).putString("alarms",alarms.toString()).putStringSet("delivered",delivered.intersect(signatures)).commit()
        for(id in old.keys) if(id !in active) {
            cancel(c,id)
            (c.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager).cancel(id,0)
        }
        scheduleAll(c,force)
        AgendaWidget.refresh(c)
    }
    fun allowed(c:Context):Boolean =
        (Build.VERSION.SDK_INT<33||c.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS)==PackageManager.PERMISSION_GRANTED)
        && NotificationManagerCompat.from(c).areNotificationsEnabled()
    private fun channel(c:Context,silent:Boolean):String {
        val id=if(silent)"reminders_silent" else "reminders"
        if(Build.VERSION.SDK_INT>=26){
            val nm=c.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val ch=NotificationChannel(id,if(silent)"Przypomnienia ciche" else "Przypomnienia",if(silent)NotificationManager.IMPORTANCE_LOW else NotificationManager.IMPORTANCE_DEFAULT)
            if(silent){ch.setSound(null,null);ch.enableVibration(false)}
            nm.createNotificationChannel(ch)
        }
        return id
    }
    fun channelAllowed(c:Context,silent:Boolean):Boolean {
        if(!allowed(c))return false
        if(Build.VERSION.SDK_INT<26)return true
        val nm=c.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        return nm.getNotificationChannel(channel(c,silent))?.importance != NotificationManager.IMPORTANCE_NONE
    }
    fun reminder(c:Context,title:String,body:String,silent:Boolean,id:String?):Boolean{
        if(!channelAllowed(c,silent))return false
        val nm=c.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val builder=if(Build.VERSION.SDK_INT>=26)Notification.Builder(c,channel(c,silent))else Notification.Builder(c)
        if(Build.VERSION.SDK_INT<26){builder.setDefaults(if(silent)0 else Notification.DEFAULT_SOUND)}
        val note=builder.setSmallIcon(R.drawable.ic_reminder).setContentTitle(title).setContentText(body)
            .setContentIntent(open(c,id)).setAutoCancel(true).setVisibility(Notification.VISIBILITY_PRIVATE)
            .setCategory(Notification.CATEGORY_REMINDER).build()
        nm.notify(id?:"pa-test",0,note);return true
    }
    fun testNotification(c:Context,silent:Boolean)=reminder(c,"Personal Assistant","Test powiadomienia lokalnego",silent,null)
    fun diagnostics(c:Context):Map<String,Any> {
        val pm=c.getSystemService(Context.POWER_SERVICE) as PowerManager
        val cm=c.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        val cap=cm.getNetworkCapabilities(cm.activeNetwork)
        val rows=arr(c);val delivered=prefs(c).getStringSet("delivered",emptySet())?:emptySet()
        var pending=0
        for(i in 0 until rows.length()){val a=rows.getJSONObject(i);if(signature(a) !in delivered)pending++}
        return mapOf("permission" to allowed(c),"normalChannel" to channelAllowed(c,false),"silentChannel" to channelAllowed(c,true),
            "lowPower" to pm.isPowerSaveMode,"network" to (cap?.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED)==true),
            "pending" to pending,"pendingApproximate" to true)
    }
    fun scheduleAll(c:Context, force:Boolean=false){
        val alarms=arr(c);val manager=c.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val delivered=prefs(c).getStringSet("delivered",emptySet())?:emptySet()
        if(!allowed(c))return
        for(i in 0 until alarms.length()){
            val a=alarms.getJSONObject(i);val id=a.getString("id");val whenMs=a.getLong("when")
            if(signature(a) in delivered)continue
            if(!force && intent(c,id,PendingIntent.FLAG_NO_CREATE)!=null)continue
            val pi=intent(c,id,PendingIntent.FLAG_UPDATE_CURRENT)?:continue
            // Inexact alarm, deliberately not requesting exact-alarm privileges.
            manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP,maxOf(whenMs,System.currentTimeMillis()+1000),pi)
        }
    }
}
class AlarmReceiver:BroadcastReceiver(){
    override fun onReceive(c:Context,intent:Intent){
        val id=intent.data?.lastPathSegment?:return
        val rows=NativeData.arr(c)
        for(i in 0 until rows.length()){
            val a=rows.getJSONObject(i)
            if(a.getString("id")!=id)continue
            val at=a.getLong("when")
            if(at>System.currentTimeMillis()+1000){NativeData.cancel(c,id);NativeData.scheduleAll(c,true);return}
            val sig=NativeData.signature(a);val delivered=NativeData.prefs(c).getStringSet("delivered",emptySet())?.toMutableSet()?:mutableSetOf()
            NativeData.cancel(c,id)
            if(sig in delivered)return
            if(!NativeData.reminder(c,a.getString("title"),a.getString("body"),a.optBoolean("silent",false),id))return
            delivered.add(sig)
            NativeData.prefs(c).edit().putStringSet("delivered",delivered).apply()
            return
        }
    }
}
class BootReceiver:BroadcastReceiver(){
    override fun onReceive(c:Context,intent:Intent){if(intent.action==Intent.ACTION_BOOT_COMPLETED){NativeData.scheduleAll(c,true);AgendaWidget.refresh(c)}}
}
open class AgendaWidget:AppWidgetProvider(){
    open val key="agenda"
    override fun onUpdate(c:Context,manager:AppWidgetManager,ids:IntArray){ for(id in ids) update(c,manager,id,key) }
    companion object{
        fun refresh(c:Context){
            val manager=AppWidgetManager.getInstance(c)
            val providers=listOf(AgendaWidget::class.java to "agenda",TaskWidget::class.java to "tasks",ShiftWidget::class.java to "shift",ShoppingWidget::class.java to "shopping",BudgetWidget::class.java to "budget",ReminderWidget::class.java to "reminders",TodayWidget::class.java to "today")
            for((cls,key) in providers){
                for(id in manager.getAppWidgetIds(ComponentName(c,cls)))update(c,manager,id,key)
            }
        }
        private fun update(c:Context,manager:AppWidgetManager,id:Int,key:String){
            val raw=NativeData.prefs(c).getString("widget","{}")?:"{}"
            val data=JSONObject(raw).optJSONObject(key)?:JSONObject()
            val lines=data.optJSONArray("lines")?:JSONArray()
            val text=(0 until lines.length()).joinToString("\n"){lines.optString(it)}
            val views=RemoteViews(c.packageName,R.layout.agenda_widget)
            views.setTextViewText(R.id.widget_title,data.optString("title","Personal Assistant"))
            views.setTextViewText(R.id.widget_subtitle,data.optString("subtitle","Otwórz aplikację"))
            views.setTextViewText(R.id.widget_lines,text)
            views.setOnClickPendingIntent(R.id.widget_root,NativeData.open(c))
            manager.updateAppWidget(id,views)
        }
    }
}
class TaskWidget:AgendaWidget(){override val key="tasks"}
class ShiftWidget:AgendaWidget(){override val key="shift"}
class ShoppingWidget:AgendaWidget(){override val key="shopping"}
class BudgetWidget:AgendaWidget(){override val key="budget"}

class ReminderWidget:AgendaWidget(){override val key="reminders"}
class TodayWidget:AgendaWidget(){override val key="today"}
