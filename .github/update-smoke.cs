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

        var settings=asm.GetType("PetSettings");
        string keySeen=null;int valueSeen=-1;
        var changed=(Action<string,int>)((name,v)=>{keySeen=name;valueSeen=v;});
        using(var form=(Form)Activator.CreateInstance(settings,Hidden,null,new object[]{changed},null)) {
            settings.GetMethod("Display",Hidden).Invoke(form,new object[]{67,100,480});
            var sliders=form.Controls.OfType<TrackBar>().ToArray();
            var volume=sliders.Single(x=>x.AccessibleName=="Громкость");
            var size=sliders.Single(x=>x.AccessibleName=="Размер Кабанезе");
            if(volume.Value!=67 || size.Value!=100)throw new Exception("Incorrect displayed preferences");
            size.Value=size.Maximum;
            typeof(TrackBar).GetMethod("OnScroll",Hidden).Invoke(size,new object[]{EventArgs.Empty});
            if(keySeen!="size" || valueSeen!=0)throw new Exception("Full-screen scale missing");
            volume.Value=12;
            typeof(TrackBar).GetMethod("OnScroll",Hidden).Invoke(volume,new object[]{EventArgs.Empty});
            if(keySeen!="volume" || valueSeen!=12)throw new Exception("Volume callback missing");
        }
    }
}
