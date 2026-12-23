using CUE4Parse.FileProvider;
using CUE4Parse.UE4.Versions;
using CUE4Parse.Encryption.Aes;
using CUE4Parse.UE4.Objects.Core.Misc;
using CUE4Parse.UE4.Assets.Exports.Texture;
using CUE4Parse.UE4.Assets.Exports.StaticMesh;
using CUE4Parse.UE4.Assets.Exports.SkeletalMesh;
using Newtonsoft.Json;
Serilog.Log.Logger=Serilog.ConsoleLoggerConfigurationExtensions.Console(new Serilog.LoggerConfiguration().WriteTo).CreateLogger();
var cmd=args[0]; var dir=args[1]; var game=Enum.Parse<EGame>(args[2]);
if(cmd=="api"){ foreach(var a in new[]{System.Reflection.Assembly.Load("CUE4Parse-Conversion"),System.Reflection.Assembly.Load("CUE4Parse")}) foreach(var t in a.GetExportedTypes().Where(t=>System.Text.RegularExpressions.Regex.IsMatch(t.FullName,dir)).OrderBy(t=>t.FullName)){ Console.WriteLine(t.FullName); foreach(var m in t.GetMembers(System.Reflection.BindingFlags.Public|System.Reflection.BindingFlags.Instance|System.Reflection.BindingFlags.Static|System.Reflection.BindingFlags.DeclaredOnly)) if(!m.Name.StartsWith("get_")&&!m.Name.StartsWith("set_")) Console.WriteLine("   "+m); } return; }
var p=new DefaultFileProvider(new DirectoryInfo(dir),SearchOption.AllDirectories,new VersionContainer(game),StringComparer.OrdinalIgnoreCase);
p.Initialize(); p.SubmitKey(new FGuid(),new FAesKey(new byte[32])); p.PostMount();
if(game>=EGame.GAME_UE5_0&&dir.Contains("ak105")) p.MappingsContainer=new Maps();
if(cmd=="list"){ foreach(var f in p.Files.Values.OrderBy(f=>f.Path)) Console.WriteLine($"{f.Size}\t{f.Path}"); return; }
if(cmd=="raw"){ var r=new System.Text.RegularExpressions.Regex(args[3],System.Text.RegularExpressions.RegexOptions.IgnoreCase); Directory.CreateDirectory(args[4]); foreach(var f in p.Files.Values.Where(f=>r.IsMatch(f.Path))){ var o=Path.Combine(args[4],f.Path.Replace('/','~')); File.WriteAllBytes(o,f.Read()); Console.WriteLine(o);} return; }
if(cmd=="exports"){ var r=new System.Text.RegularExpressions.Regex(args[3],System.Text.RegularExpressions.RegexOptions.IgnoreCase); foreach(var f in p.Files.Values.Where(f=>f.Path.EndsWith(".uasset")&&r.IsMatch(f.Path))){ var k=(CUE4Parse.UE4.Assets.Package)p.LoadPackage(f); Console.WriteLine("## "+f.Path+" hdr="+k.Summary.TotalHeaderSize+" flags="+k.Summary.PackageFlags); for(int i=0;i<k.ExportMap.Length;i++){var e=k.ExportMap[i]; Console.WriteLine($" exp {i} {e.ObjectName.Text} class={e.ClassIndex.Name} off={e.SerialOffset-k.Summary.TotalHeaderSize} size={e.SerialSize}");} for(int i=0;i<k.ImportMap.Length;i++) Console.WriteLine($" imp {i} {k.ImportMap[i].ObjectName.Text} : {k.ImportMap[i].ClassName.Text}"); Console.WriteLine(" names "+string.Join(" | ",k.NameMap.Select(n=>n.Name))); } return; }
if(cmd=="export"){ // malla + textura
  var r=new System.Text.RegularExpressions.Regex(args[3],System.Text.RegularExpressions.RegexOptions.IgnoreCase); var outp=args[4];
  var opt=Opt(new(){["MeshFormat"]=CUE4Parse_Conversion.Options.EMeshFormat.Gltf2,["MeshQuality"]=CUE4Parse_Conversion.Options.EMeshQuality.Highest,["TextureFormat"]=CUE4Parse_Conversion.Options.ETextureFormat.Png,["ExportMaterials"]=false,["NaniteMeshFormat"]=CUE4Parse_Conversion.Options.ENaniteMeshFormat.NoNanite});
  var ses=new CUE4Parse_Conversion.ExportSession(null); int n=0;
  foreach(var f in p.Files.Values.Where(f=>f.Path.EndsWith(".uasset")&&r.IsMatch(f.Path))){ try{ foreach(var e in Sel(Load(p,f))) if(e is UTexture||e is UStaticMesh||e is USkeletalMesh){ ses.Add(e); n++; } }catch(Exception x){Console.WriteLine("ERR "+f.Path+" "+x.Message.Split('\n')[0]);} }
  Console.WriteLine("queued "+n); var res=await ses.RunAsync(outp,opt,null,default); foreach(var q in res) if(!q.ToString().Contains("Success = True")) Console.WriteLine(q); Console.WriteLine("results "+res.Count); return; }
if(cmd=="mesh"){ // malla entera, sin tocar: cabecera json + posiciones, normales, tangentes, uv, colores, indices
 var r=new System.Text.RegularExpressions.Regex(args[3],System.Text.RegularExpressions.RegexOptions.IgnoreCase); Directory.CreateDirectory(args[4]); int n=0;
 Parallel.ForEach(p.Files.Values.Where(f=>f.Path.EndsWith(".uasset")&&r.IsMatch(f.Path)).ToArray(),new ParallelOptions{MaxDegreeOfParallelism=2},f=>{ try{ foreach(var e in p.LoadPackage(f).GetExports()) if(e is UStaticMesh m&&m.RenderData?.LODs!=null){
  int li=0; while(li<m.RenderData.LODs.Length&&(m.RenderData.LODs[li].SkipLod||m.RenderData.LODs[li].PositionVertexBuffer==null)) li++; if(li==m.RenderData.LODs.Length){ Console.WriteLine("ERR sin LOD "+f.Path); continue; }
  var l=m.RenderData.LODs[li]; var V=l.PositionVertexBuffer.Verts; var U=l.VertexBuffer.UV; int nu=l.VertexBuffer.NumTexCoords; var C=l.ColorVertexBuffer?.Data; bool hc=C!=null&&C.Length==V.Length; var I=l.IndexBuffer; int ni=I.Length;
  object body=null; try{ body=m.BodySetup?.Load(); }catch(Exception){}
  var hd=System.Text.Encoding.UTF8.GetBytes(JsonConvert.SerializeObject(new{name=m.Name,path=f.Path,lod=li,nv=V.Length,nu,ni,col=hc,mats=m.StaticMaterials!=null?m.StaticMaterials.Select(q=>q.MaterialInterface?.Name).ToArray():m.Materials.Select(q=>q?.Name).ToArray(),sections=l.Sections.Select(q=>new{m=q.MaterialIndex,i=q.FirstIndex,n=q.NumTriangles,s=q.bCastShadow,c=q.bEnableCollision}).ToArray(),lods=m.RenderData.LODs.Length,body}));
  using var w=new BinaryWriter(File.Create(Path.Combine(args[4],m.Name+".msh"))); w.Write(hd.Length); w.Write(hd);
  foreach(var v in V){ w.Write((float)v.X); w.Write((float)v.Y); w.Write((float)v.Z); }
  foreach(var u in U){ var N=u.Normal; w.Write((float)N[2].X); w.Write((float)N[2].Y); w.Write((float)N[2].Z); w.Write((float)N[2].W); }
  foreach(var u in U){ var N=u.Normal; w.Write((float)N[0].X); w.Write((float)N[0].Y); w.Write((float)N[0].Z); w.Write((float)N[0].W); }
  for(int k=0;k<nu;k++) foreach(var u in U){ w.Write(u.UV[k].U); w.Write(u.UV[k].V); }
  if(hc) foreach(var c in C){ w.Write(c.R); w.Write(c.G); w.Write(c.B); w.Write(c.A); }
  for(int k=0;k<ni;k++) w.Write((uint)I[k]); Interlocked.Increment(ref n); } }catch(Exception x){ Console.WriteLine("ERR "+f.Path+" "+x.GetType().Name+" "+x.Message.Split('\n')[0]); } }); Console.WriteLine("mallas "+n); return; }
if(cmd=="paint"){ // colores pintados pieza a pieza en el nivel
 var r=new System.Text.RegularExpressions.Regex(args[3],System.Text.RegularExpressions.RegexOptions.IgnoreCase); foreach(var f in p.Files.Values.Where(f=>f.Path.EndsWith(".umap")&&r.IsMatch(f.Path))){ var o=Path.Combine(args[4],Path.GetFileNameWithoutExtension(f.Path)); Directory.CreateDirectory(o); int i=-1,n=0; foreach(var e in p.LoadPackage(f).GetExports()){ i++; if(e is CUE4Parse.UE4.Assets.Exports.Component.StaticMesh.UStaticMeshComponent c&&c.LODData!=null&&c.LODData.Length>0&&c.LODData[0].OverrideVertexColors?.Data is {Length:>0} D){ var b=new byte[D.Length*4]; for(int k=0;k<D.Length;k++){ b[4*k]=D[k].R; b[4*k+1]=D[k].G; b[4*k+2]=D[k].B; b[4*k+3]=D[k].A; } File.WriteAllBytes(Path.Combine(o,i+".col"),b); n++; } } Console.WriteLine(f.Path+" pintadas "+n); } return; }
if(cmd=="maptex"){ // texturas metidas en un nivel o en su luz: nombre.formato.anchoxalto.raw
 var r=new System.Text.RegularExpressions.Regex(args[3],System.Text.RegularExpressions.RegexOptions.IgnoreCase); var nm=new System.Text.RegularExpressions.Regex(args[5]); var opt=Opt(new(){["TextureFormat"]=CUE4Parse_Conversion.Options.ETextureFormat.Png}); foreach(var f in p.Files.Values.Where(f=>(f.Path.EndsWith(".umap")||f.Path.EndsWith(".uasset"))&&r.IsMatch(f.Path))){ var o=Path.Combine(args[4],Path.GetFileNameWithoutExtension(f.Path)); Directory.CreateDirectory(o); int n=0; var k=(CUE4Parse.UE4.Assets.Package)p.LoadPackage(f); for(int i=0;i<k.ExportMap.Length;i++) if(k.ExportMap[i].ClassIndex.Name.EndsWith("Texture2D")&&nm.IsMatch(k.ExportMap[i].ObjectName.Text)) try{ var t=(UTexture2D)k.ExportsLazy[i].Value; var c=CUE4Parse_Conversion.Textures.TextureDecoder.Decode(t,opt,default); File.WriteAllBytes(Path.Combine(o,$"{i}.{t.Name}.{t.Format}.{c.PixelFormat}.{c.Width}x{c.Height}.raw"),c.Data); n++; }catch(Exception x){ Console.WriteLine("ERR "+k.ExportMap[i].ObjectName.Text+" "+x.Message.Split('\n')[0]); } Console.WriteLine(f.Path+" texturas "+n); } return; }
if(cmd=="sk"){ var r=new System.Text.RegularExpressions.Regex(args[3],System.Text.RegularExpressions.RegexOptions.IgnoreCase);
 foreach(var f in p.Files.Values.Where(f=>f.Path.EndsWith(".uasset")&&r.IsMatch(f.Path))) foreach(var e in Sel(Load(p,f))) if(e is USkeletalMesh m){ Console.WriteLine("## "+f.Path); Console.WriteLine("mats "+string.Join(", ",m.SkeletalMaterials.Select(q=>q.MaterialSlotName+"="+q.MaterialInterface?.Name))); var B=m.ReferenceSkeleton; for(int i=0;i<B.FinalRefBoneInfo.Length;i++){var t=B.FinalRefBonePose[i]; Console.WriteLine($" bone {i} {B.FinalRefBoneInfo[i].Name.Text} par={B.FinalRefBoneInfo[i].ParentIndex} T={t.Translation} R={t.Rotation}");} foreach(var l in m.LODModels){ Console.WriteLine($" LOD verts={l.NumVertices} uv={l.NumTexCoords} idx={l.Indices?.Length} sec="+string.Join(" ",l.Sections.Select(z=>$"[m{z.MaterialIndex} i{z.BaseIndex}+{z.NumTriangles}t v{z.BaseVertexIndex}+{z.NumVertices} dis={z.bDisabled}]"))+$" vb={l.VertexBufferGPUSkin?.VertsFloat?.Length} col={l.ColorVertexBuffer?.Data?.Length} bones="+string.Join(",",l.Sections.Select(z=>z.BoneMap?.Length))); } } return; }
if(cmd=="tex"){ var r=new System.Text.RegularExpressions.Regex(args[3],System.Text.RegularExpressions.RegexOptions.IgnoreCase); foreach(var f in p.Files.Values.Where(f=>f.Path.EndsWith(".uasset")&&r.IsMatch(f.Path))) try{ foreach(var e in Sel(Load(p,f))) if(e is UTexture2D t) Console.WriteLine($"{t.Format}\t{t.PlatformData.SizeX}x{t.PlatformData.SizeY}\t{f.Path}"); }catch(Exception x){ Console.WriteLine("ERR "+f.Path+" "+x.Message.Split('\n')[0]); } return; }
var filt=new System.Text.RegularExpressions.Regex(args[3],System.Text.RegularExpressions.RegexOptions.IgnoreCase); var outd=args[4];
foreach(var f in p.Files.Values.Where(f=>(f.Path.EndsWith(".uasset")||f.Path.EndsWith(".umap"))&&filt.IsMatch(f.Path)).OrderBy(f=>f.Path)){
  try{
    var pkg=p.LoadPackage(f);
    if(cmd=="json"){ var o=Path.Combine(outd,Path.GetFileNameWithoutExtension(f.Path)+".json"); Directory.CreateDirectory(outd); File.WriteAllText(o,JsonConvert.SerializeObject(pkg.GetExports(),Formatting.Indented)); Console.WriteLine(o+" "+new FileInfo(o).Length); }
  }catch(Exception e){ Console.WriteLine("ERR "+f.Path+" "+e.GetType().Name+" "+e.Message.Split('\n')[0]); }
}

static CUE4Parse_Conversion.Options.ExportOptions Opt(Dictionary<string,object> d){ var c=typeof(CUE4Parse_Conversion.Options.ExportOptions).GetConstructors()[0]; var ps=c.GetParameters(); var a=ps.Select(q=>{ foreach(var k in d) if(string.Equals(k.Key,q.Name,StringComparison.OrdinalIgnoreCase)) return k.Value; return q.HasDefaultValue?(q.DefaultValue is null?null:(q.ParameterType.IsEnum?Enum.ToObject(q.ParameterType,q.DefaultValue):q.DefaultValue)):(q.ParameterType.IsValueType?Activator.CreateInstance(q.ParameterType):null);}).ToArray(); Console.WriteLine("opts "+string.Join(", ",ps.Zip(a,(q,v)=>q.Name+"="+v))); return (CUE4Parse_Conversion.Options.ExportOptions)c.Invoke(a); }

class Maps:CUE4Parse.MappingsProvider.ITypeMappingsProvider{ public CUE4Parse.MappingsProvider.TypeMappings MappingsForGame{get;}=Mk(); static CUE4Parse.MappingsProvider.TypeMappings Mk(){ var t=new CUE4Parse.MappingsProvider.TypeMappings(); var P=new Dictionary<int,CUE4Parse.MappingsProvider.PropertyInfo>{[0]=new(0,"bHasVertexColors",new CUE4Parse.MappingsProvider.PropertyType("BoolProperty"))}; t.Types["SkeletalMesh"]=new CUE4Parse.MappingsProvider.Struct(t,"SkeletalMesh",null,P,1); return t; } public void Load(string path,StringComparer c=null){} public void Load(byte[] b,StringComparer c=null){} public void Reload(){} }

partial class Program{
 static IEnumerable<CUE4Parse.UE4.Assets.Exports.UObject> Sel(CUE4Parse.UE4.Assets.IPackage k){ if(k is CUE4Parse.UE4.Assets.Package q){ for(int i=0;i<q.ExportMap.Length;i++) if(q.ExportMap[i].ClassIndex.Name is "SkeletalMesh" or "StaticMesh" or "Texture2D"){ CUE4Parse.UE4.Assets.Exports.UObject o=null; try{ o=q.ExportsLazy[i].Value; }catch(Exception e){ Console.WriteLine("ERR "+q.Name+" "+e.Message.Split('\n')[0]); } if(o!=null) yield return o; } } else foreach(var o in k.GetExports()) yield return o; }
 static bool Bad(double d)=>double.IsNaN(d)||Math.Abs(d)>5000||(d!=0&&Math.Abs(d)<1e-12);
 public static CUE4Parse.UE4.Assets.IPackage Load(DefaultFileProvider p,CUE4Parse.FileProvider.Objects.GameFile f){
  var k=Load(p,f,false); if(p.MappingsContainer!=null&&k is CUE4Parse.UE4.Assets.Package q) for(int i=0;i<q.ExportMap.Length;i++) if(q.ExportMap[i].ClassIndex.Name=="SkeletalMesh"){ var m=q.ExportsLazy[i].Value as USkeletalMesh; if(m?.LODModels==null||m.LODModels.Length==0||m.LODModels[0].NumVertices==0) return Load(p,f,true); }
  return k; }
 public static CUE4Parse.UE4.Assets.IPackage Load(DefaultFileProvider p,CUE4Parse.FileProvider.Objects.GameFile f,bool col){
  if(p.MappingsContainer==null) return p.LoadPackage(f);
  var a=f.Read(); var b0=f.Path[..^7]; byte[] G(string e)=>p.Files.TryGetValue(b0+e,out var g)?g.Read():null;
  var x=G(".uexp"); var blk=G(".ubulk"); var k=(CUE4Parse.UE4.Assets.Package)p.LoadPackage(f); int H=k.Summary.TotalHeaderSize;
  for(int i=0;i<k.ExportMap.Length;i++){ var e=k.ExportMap[i]; var c=e.ClassIndex.Name; long s=e.SerialOffset-H,n=e.SerialSize; int o=-1;
   int I(long q)=>BitConverter.ToInt32(x,(int)q); double Db(long q)=>BitConverter.ToDouble(x,(int)q);
   if(c=="SkeletalMesh"){ for(long q=s+6;q<s+n-80;q++){ if(x[q]>3||x[q+1]>3) continue; bool ok=true; for(int j=0;j<7&&ok;j++) if(Bad(Db(q+2+8*j))) ok=false; if(!ok) continue; double ex=Db(q+26),ey=Db(q+34),ez=Db(q+42),R=Db(q+50); if(ex<=0||ey<=0||ez<=0||R<Math.Max(ex,Math.Max(ey,ez))*.9||R>1.8*(ex+ey+ez)) continue; int m=I(q+58); if(m<1||m>64) continue; int im=I(q+62); if(im>0||im<-k.ImportMap.Length) continue; o=(int)q; break; } }
   else if(c=="StaticMesh"){ for(long q=s+6;q<s+n-40;q++) if(x[q]<=3&&x[q+1]<=3&&I(q+2)==1&&I(q+6)>=0&&I(q+6)<=k.ExportMap.Length&&I(q+10)>=0&&I(q+10)<=k.ExportMap.Length&&(I(q+6)>0&&k.ExportMap[I(q+6)-1].ClassIndex.Name=="BodySetup")){ o=(int)q; break; } }
   else if(c=="Texture2D"){ for(long q=s+6;q<s+n-24;q++) if(x[q]<=3&&x[q+1]<=3&&x[q+2]<=3&&x[q+3]<=3&&I(q+4)==1&&I(q+8)==1){ int nm=I(q+12); if(nm>=0&&nm<k.NameMap.Length&&I(q+16)==0&&k.NameMap[nm].Name.StartsWith("PF_")){ o=(int)q; break; } } }
   if(o<0){ if(c is "SkeletalMesh" or "StaticMesh" or "Texture2D") Console.WriteLine("NOFIND "+c+" "+f.Path); continue; }
   int hd=col&&c=="SkeletalMesh"?7:6; x[o-hd]=0;x[o-hd+1]=1; if(hd==7){x[o-6]=3;x[o-5]=1;}x[o-4]=x[o-3]=x[o-2]=x[o-1]=0;
   var pat=BitConverter.GetBytes(e.SerialSize).Concat(BitConverter.GetBytes(e.SerialOffset)).ToArray(); int at=a.AsSpan().IndexOf(pat); if(at<0) throw new Exception("no export entry");
   long no=H+o-hd, ns=s+n-(o-hd); BitConverter.GetBytes(ns).CopyTo(a,at); BitConverter.GetBytes(no).CopyTo(a,at+8);
  }
  CUE4Parse.UE4.Readers.FArchive A(string n,byte[] d)=>d==null?null:new CUE4Parse.UE4.Readers.FByteArchive(n,d,p.Versions); return new CUE4Parse.UE4.Assets.Package(A(b0+".uasset",a),A(b0+".uexp",x),A(b0+".ubulk",blk),(CUE4Parse.UE4.Readers.FArchive)null,p,true);
 }
}
