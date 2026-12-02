# Bilibili Fast Downloader (yt-dlp) — မြန်မာလမ်းညွှန်

Mimi Downloader နှေးရတဲ့ အကြောင်းရင်း: သူက connection ၁ ခုတည်းနဲ့ ဆွဲတယ်။ Bilibili CDN က connection တစ်ခုချင်းကို speed ကန့်သတ်တော့ နှေးတယ်။
ဒီ script က yt-dlp ကို သုံးပြီး ဖိုင်အပိုင်းတွေကို **connection ၈ ခုနဲ့ တပြိုင်နက်** ဆွဲတာမို့ အများကြီး ပိုမြန်တယ်။

## သုံးနည်း
1. `bili_fast.bat` ကို double-click ပါ။
2. ပထမအကြိမ်မှာ yt-dlp.exe (မရှိရင်) နဲ့ ffmpeg (Mimi folder ထဲမှာ မတွေ့ရင်) အလိုအလျောက် ဒေါင်းမယ် — ခဏစောင့်ပါ။ နောက်အကြိမ်တွေ ချက်ချင်းပွင့်တယ်။
3. မေးခွန်း: "Are you logged in to Bilibili in Chrome?" 
   - HD quality လိုချင်ရင် Chrome မှာ bilibili.com ကို အရင် login ဝင်ထား၊ Chrome ကို ပိတ်ပြီး `y` လို့ရိုက်ပါ။
   - login မဝင်ထားရင် Enter ပဲနှိပ်ပါ — ဒေါင်းလို့ရပေမယ့် quality ကန့်သတ်ခံရနိုင်တယ်။ (Mimi ထဲက login က Chrome နဲ့ မဆိုင်ပါ၊ သီးခြားပါ။)
4. ဗီဒီယို URL ကူးထည့်ပါ။
5. ရနိုင်တဲ့ quality စာရင်း ပေါ်လာမယ် — resolution, codec (H.264 / HEVC / AV1), FPS, **အတိအကျ MB** (video သက်သက် + audio ပါတဲ့ စုစုပေါင်း) ပြပေးတယ်။ လိုချင်တဲ့ နံပါတ်ကို ရိုက်ထည့်ရုံပဲ။ စာရင်းမပေါ်ရင် အရင် quick choice (1/2/3) ကို fallback အနေနဲ့ ပြပေးမယ်။
6. ပြီးရင် `Downloads\Bilibili` folder ထဲမှာ MP4 ရမယ် — video နာမည်နဲ့ နာမည်တူ **thumbnail JPG** ပါ တစ်ခါတည်း တွဲဆွဲပေးတယ်။ နောက်တစ်ခု ဆက်ဒေါင်းချင်ရင် URL ထပ်ထည့်ရုံပဲ၊ ထွက်ချင်ရင် URL နေရာ ဗလာထားပြီး Enter နှိပ်ပါ။

## မှတ်ချက်
- Download ရပ်သွားရင် တူညီတဲ့ URL ကို ပြန်ထည့်ပါ — yt-dlp က ကျန်တဲ့နေရာက ဆက်ဆွဲပေးတယ် (resume ရတယ်)။
- Bangumi (ရုပ်ရှင်/series) link တွေလည်း ရတယ်။ Playlist link ဆိုရင် ပထမဗီဒီယိုပဲ ဆွဲမယ် (`--no-playlist` ထည့်ထားတယ်)။
- Error မှာ 403 / cookie error ပြရင် Chrome ကို လုံးဝပိတ်ပြီး ပြန် run၊ `y` ရွေးပါ။
- Error ဆက်တက်ရင် window ကို screenshot ရိုက်ပို့ပါ။
