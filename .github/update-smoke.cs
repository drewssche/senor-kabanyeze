using System;
using System.IO;
using System.Diagnostics;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.Wpf;
using System.Reflection;
using System.Threading;
using System.Threading.Tasks;
using System.Windows.Forms;
using System.Windows.Threading;

public static class KabanezeReleaseSmoke {
    const BindingFlags Hidden = BindingFlags.Static | BindingFlags.Instance | BindingFlags.NonPublic;
    [STAThread] public static void Main(string[] args){Run(args[0],args[1],args[2],File.ReadAllText(args[3]));}
    public static void Run(string actor,string version,string portable,string receipt) {
        // The desktop entry point runs within WPF's dispatcher. Use the same synchronization context.
        SynchronizationContext.SetSynchronizationContext(new DispatcherSynchronizationContext(Dispatcher.CurrentDispatcher));
        string dir=Path.GetDirectoryName(actor);
        AppDomain.CurrentDomain.AssemblyResolve+=(s,e)=>{
            string dependency=Path.Combine(dir,new AssemblyName(e.Name).Name+".dll");
            return File.Exists(dependency)?Assembly.LoadFrom(dependency):null;
        };
        var asm=Assembly.LoadFrom(actor);
        var rel=asm.GetType("WindowsRelease");
        var key=Path.Combine(dir,"release-key.txt");
        var parse=rel.GetMethod("Parse",Hidden);
        var record=parse.Invoke(null,new object[]{receipt,key});
        byte[] data=File.ReadAllBytes(portable);
        var verify=rel.GetMethod("Verify",Hidden);
        if(record==null || !(bool)verify.Invoke(record,new object[]{data}))throw new Exception("Signature or SHA-256 failure");
        data[32]^=1;
        if((bool)verify.Invoke(record,new object[]{data}))throw new Exception("Changed payload accepted");
        data[32]^=1;
        if(parse.Invoke(null,new object[]{"0.0.0"+receipt.Substring(version.Length),key})!=null)throw new Exception("Changed version accepted");

        Exception failure = null;
        Dispatcher.CurrentDispatcher.BeginInvoke(new Action(async delegate {
            try { await CheckSettings(asm, dir); }
            catch (Exception e) { failure = e; }
            finally { Dispatcher.CurrentDispatcher.BeginInvokeShutdown(DispatcherPriority.Background); }
        }));
        Dispatcher.Run();
        if (failure != null) throw new Exception("Settings check failed", failure);
    }

    static async Task Until(CoreWebView2 view, string expression) {
        var watch = Stopwatch.StartNew();
        while (watch.Elapsed < TimeSpan.FromSeconds(35)) {
            if (await view.ExecuteScriptAsync(expression) == "true") return;
            await Task.Delay(100);
        }
        throw new TimeoutException("Settings check timed out while waiting for " + expression);
    }

    static async Task CheckSettings(Assembly asm, string dir) {
        CoreWebView2Environment.SetLoaderDllFolderPath(dir);
        string profile = Path.Combine(Path.GetTempPath(), "KabanezeSettings-" + Guid.NewGuid().ToString("N"));
        var env = await CoreWebView2Environment.CreateAsync(null, profile);
        var web = new WebView2();
        var window = new System.Windows.Window { Content = web, Width = 280, Height = 180 };
        window.Show();
        try {
            await web.EnsureCoreWebView2Async(env);
            var main = web.CoreWebView2;
            main.NavigateToString("<script>window.received=[]; window.petHerald={command:m=>received.push(m),dismissSettings:()=>{}}</script>");
            await Until(main, "!!window.petHerald");
            var type = asm.GetType("PetHerald", true);
            var panel = Activator.CreateInstance(type, Hidden, null, new object[]{main, env, Path.Combine(dir,"Pet"), "settings.kabaneze.test"}, null);
            try {
                type.GetMethod("Show", Hidden).Invoke(panel, new object[]{true});
                var controls = (WebView2)type.GetField("controls", Hidden).GetValue(panel);
                await Until(main, "received.some(m=>m.action==='state')");
                var ui = controls.CoreWebView2;
                await Until(ui, "document.querySelector('#herald-tab').getAttribute('aria-selected') === 'true'");
                await ui.ExecuteScriptAsync("document.querySelector('#general-tab').click()");
                const string state = "heraldState:{\"general\":{\"volume\":67,\"size\":100,\"maximum\":480},\"enabled\":false,\"labels\":[],\"selected\":[]}";
                type.GetMethod("Handle", Hidden).Invoke(panel, new object[]{state});
                await Until(ui, "document.querySelector('#volume').value==='67' && document.querySelector('#size').max==='480' && !document.querySelector('#size').disabled");
                await ui.ExecuteScriptAsync("for(const [id,v] of [['size',480],['volume',12]]){const s=document.getElementById(id);s.value=v;s.dispatchEvent(new Event('input'))}");
                await Until(main, "received.some(m=>m.key==='size'&&m.value===0) && received.some(m=>m.key==='volume'&&m.value===12)");
            } finally { type.GetMethod("Close", Hidden).Invoke(panel, null); }
            // Use the release's actual notification menu for the Windows installation guide.
            var companion = asm.GetType("Companion", true);
            var actorWindow = (System.Windows.Window)Activator.CreateInstance(companion, true);
            var tray = (NotifyIcon)companion.GetField("tray", Hidden).GetValue(actorWindow);
            try {
                var menu = tray.ContextMenuStrip;
                ((ToolStripItem)companion.GetField("connectBitrix",Hidden).GetValue(actorWindow)).Available = true;
                ((ToolStripItem)companion.GetField("preferences",Hidden).GetValue(actorWindow)).Enabled = true;
                ((ToolStripMenuItem)companion.GetField("music",Hidden).GetValue(actorWindow)).Checked = true;
                menu.Show(new System.Drawing.Point(80,80));
                menu.Update();
                using(var shot = new System.Drawing.Bitmap(menu.Width, menu.Height)) {
                    menu.DrawToBitmap(shot, menu.ClientRectangle);
                    shot.Save(Path.Combine(Environment.GetEnvironmentVariable("RUNNER_TEMP"), "kabaneze-menu.png"), System.Drawing.Imaging.ImageFormat.Png);
                }
                menu.Close();
            } finally { tray.Dispose(); actorWindow.Close(); }
        } finally { window.Close(); web.Dispose(); }
    }
}
