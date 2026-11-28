using System;
using System.IO;
using System.Linq;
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

        // Use a separate user-interface process on a fresh runner. The release binaries are unmodified.
        var updater=asm.GetType("ReleaseUpdates");
        var menu=new ToolStripMenuItem();
        var controller=Activator.CreateInstance(updater,Hidden,null,new object[]{menu,new Version(0,0,0),(Func<Task>)(()=>Task.FromResult(0))},null);
        var frame=new DispatcherFrame();
        bool prompted=false;
        var timer=new DispatcherTimer {Interval=TimeSpan.FromMilliseconds(120)};
        timer.Tick+=(s,e)=>{
            var prompt=Application.OpenForms.Cast<Form>().FirstOrDefault(f=>f.Text=="Обновление Кабанезе");
            if(prompt==null)return;
            var buttons=prompt.Controls.OfType<Button>().ToArray();
            if(!buttons.Any(b=>b.Text=="Обновить"))throw new Exception("Update action missing in result window");
            prompted=true;buttons.Single(b=>b.Text=="Позже").PerformClick();
            timer.Stop();frame.Continue=false;
        };
        // Check reads the key alongside the entry assembly. Use the packaged runtime as the test process base.
        string testKey=Path.Combine(AppDomain.CurrentDomain.BaseDirectory,"release-key.txt");
        bool copied=!File.Exists(testKey);if(copied)File.Copy(key,testKey);
        try {
            timer.Start();
            Dispatcher.CurrentDispatcher.BeginInvoke(new Action(()=>menu.PerformClick()));
            Dispatcher.PushFrame(frame);
            if(!prompted)throw new Exception("Missing version prompt");
        } finally {timer.Stop();((IDisposable)controller).Dispose();if(copied)File.Delete(testKey);}
        var appType=Type.GetType("System.Windows.Application, PresentationFramework, Version=4.0.0.0, Culture=neutral, PublicKeyToken=31bf3856ad364e35",true);
        Activator.CreateInstance(appType);
        var companion=asm.GetType("Companion");
        using(var mutex=new Mutex(false,@"Local\SirKabanyeze.Desktop")){
            companion.GetField("instance",Hidden).SetValue(null,mutex);
            if(!(bool)companion.GetMethod("AcquireInstance",Hidden).Invoke(null,null))throw new Exception("Single-instance gate busy");
            var same=Activator.CreateInstance(updater,Hidden,null,new object[]{new ToolStripMenuItem(),new Version(version),(Func<Task>)(()=>Task.FromResult(0))},null);
            var run=(Task)updater.GetMethod("Replace",Hidden).Invoke(same,new object[]{data,"https://github.com/drewssche/senor-kabaneze/releases/",new Version(version)});
            var wait=new DispatcherFrame();
            run.ContinueWith(t=>wait.Dispatcher.BeginInvoke(new Action(()=>wait.Continue=false)));
            if(!run.IsCompleted)Dispatcher.PushFrame(wait);
            run.GetAwaiter().GetResult();
            ((IDisposable)same).Dispose();
        }
    }
}
