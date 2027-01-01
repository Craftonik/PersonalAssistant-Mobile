package pl.personalassistant.personal_assistant

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.net.Uri
import androidx.exifinterface.media.ExifInterface
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors
import kotlin.math.roundToInt

object ScanBridge {
    private val worker = Executors.newSingleThreadExecutor()
    private const val maxBytes = 8L * 1024 * 1024
    private fun privateFile(activity: MainActivity, raw: Any?): File {
        require(raw is String)
        val root = File(activity.applicationInfo.dataDir).canonicalFile
        val file = File(raw).canonicalFile
        require(file.path.startsWith(root.path + File.separator))
        return file
    }
    private fun decode(file: File): Bitmap {
        require(file.isFile && file.length() in 1L..(64L*1024*1024))
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(file.path,bounds)
        require(bounds.outWidth > 0 && bounds.outHeight > 0)
        var sample=1
        while(maxOf(bounds.outWidth,bounds.outHeight)/sample>4096)sample*=2
        return BitmapFactory.decodeFile(file.path,BitmapFactory.Options().apply{inSampleSize=sample;inPreferredConfig=Bitmap.Config.ARGB_8888})
            ?: throw IllegalArgumentException("Invalid image")
    }
    private fun orient(file: File,bitmap: Bitmap): Bitmap {
        val exif=try { ExifInterface(file.path).getAttributeInt(ExifInterface.TAG_ORIENTATION,ExifInterface.ORIENTATION_NORMAL) } catch(_:Exception){ExifInterface.ORIENTATION_NORMAL}
        val m=Matrix()
        when(exif){
            ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> m.setScale(-1f,1f)
            ExifInterface.ORIENTATION_ROTATE_180 -> m.setRotate(180f)
            ExifInterface.ORIENTATION_FLIP_VERTICAL -> m.setScale(1f,-1f)
            ExifInterface.ORIENTATION_TRANSPOSE -> {m.setRotate(90f);m.postScale(-1f,1f)}
            ExifInterface.ORIENTATION_ROTATE_90 -> m.setRotate(90f)
            ExifInterface.ORIENTATION_TRANSVERSE -> {m.setRotate(-90f);m.postScale(-1f,1f)}
            ExifInterface.ORIENTATION_ROTATE_270 -> m.setRotate(-90f)
        }
        if(m.isIdentity)return bitmap
        val oriented=Bitmap.createBitmap(bitmap,0,0,bitmap.width,bitmap.height,m,true)
        if(oriented!==bitmap)bitmap.recycle()
        return oriented
    }
    fun transform(activity: MainActivity,args: Map<*,*>,prepare:Boolean,result:MethodChannel.Result){
        worker.execute {
            var bitmap:Bitmap?=null
            var output:File?=null
            var ownsOutput=false
            try {
                val input=privateFile(activity,args["input"])
                val target=privateFile(activity,args["output"])
                require(!target.exists() && target.parentFile?.isDirectory==true)
                output=target;ownsOutput=true
                var image=decode(input);bitmap=image
                if(prepare){image=orient(input,image);bitmap=image}
                val rotation=(args["rotation"] as? Number)?.toInt()?:0
                require(rotation in listOf(0,90,180,270))
                if(rotation!=0){
                    val old=image
                    image=Bitmap.createBitmap(old,0,0,old.width,old.height,Matrix().apply{setRotate(rotation.toFloat())},true)
                    if(old!==image)old.recycle()
                    bitmap=image
                }
                val rect=args["crop"] as? List<*>
                if(rect!=null){
                    require(rect.size==4)
                    val l=(rect[0] as Number).toDouble();val t=(rect[1] as Number).toDouble()
                    val r=(rect[2] as Number).toDouble();val b=(rect[3] as Number).toDouble()
                    require(l in 0.0..1.0&&r in 0.0..1.0&&t in 0.0..1.0&&b in 0.0..1.0&&r>l&&b>t)
                    val x=(l*image.width).roundToInt().coerceIn(0,image.width-1)
                    val y=(t*image.height).roundToInt().coerceIn(0,image.height-1)
                    val right=(r*image.width).roundToInt().coerceIn(x+1,image.width)
                    val bottom=(b*image.height).roundToInt().coerceIn(y+1,image.height)
                    require(right-x>=32&&bottom-y>=32)
                    val old=image
                    image=Bitmap.createBitmap(old,x,y,right-x,bottom-y)
                    if(old!==image)old.recycle()
                    bitmap=image
                }
                target.outputStream().use{ require(image.compress(Bitmap.CompressFormat.JPEG,90,it)) }
                require(target.length() in 1L..maxBytes)
                val response=mapOf("width" to image.width,"height" to image.height)
                activity.runOnUiThread{result.success(response)}
            }catch(_:Exception){
                if(ownsOutput)output?.delete()
                activity.runOnUiThread{result.error("scan_image","Nie można przygotować obrazu. Spróbuj innego zdjęcia.",null)}
            }catch(_:OutOfMemoryError){
                if(ownsOutput)output?.delete()
                activity.runOnUiThread{result.error("scan_image","Zdjęcie jest zbyt duże dla pamięci telefonu.",null)}
            }finally{bitmap?.recycle()}
        }
    }
    fun recognize(activity:MainActivity,args:Map<*,*>,result:MethodChannel.Result){
        try {
            val file=privateFile(activity,args["path"])
            require(file.isFile&&file.length() in 1L..maxBytes)
            val client=TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
            try{
                val image=InputImage.fromFilePath(activity,Uri.fromFile(file))
                client.process(image).addOnSuccessListener{ text -> result.success(text.text) }
                    .addOnFailureListener{ result.error("ocr","Nie udało się rozpoznać tekstu.",null) }
                    .addOnCompleteListener{ client.close() }
            }catch(e:Exception){client.close();throw e}
        }catch(_:Exception){result.error("ocr","Nie można otworzyć obrazu do rozpoznania tekstu.",null)}
    }
}
