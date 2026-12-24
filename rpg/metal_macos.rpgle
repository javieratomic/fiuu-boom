**FREE
// Fiuu-Boom: la grafica del Mac, con Metal.
//
// Metal no se enlaza: se abre al usarlo, y si no esta o algo no va, no hay grafica y ya esta. Se le habla como habla
// Objective-C por dentro: objc_msgSend con el objeto, el nombre del mensaje y los argumentos. El programa de la
// grafica es siempre el mismo (las rondas van en una tabla), asi que el sistema lo guarda compilado de una vez para
// otra. Son cuentas enteras y exactas, las mismas de pliegue.rpgle.
dcl-c HAY_GRAFICA 1;

dcl-pr dlAbre pointer extproc('dlopen');
  ruta  pointer value;
  como  int(10) value;
end-pr;
dcl-pr dlBusca pointer extproc('dlsym');
  donde pointer value;
  que   pointer value;
end-pr;

dcl-pr hiloClase int(10) extproc('pthread_set_qos_class_self_np');
  clase uns(10) value;
  resta int(10) value;
end-pr;

dcl-s gpEnvia pointer;              // objc_msgSend, con cada forma de argumentos que hace falta
dcl-s gpNombra pointer;             // sel_registerName
dcl-s gpClase pointer;              // objc_getClass
dcl-s gpPiscina pointer;            // objc_autoreleasePoolPush
dcl-s gpCrea  pointer;              // MTLCreateSystemDefaultDevice
dcl-pr gpLlama pointer extproc(gpNombra);
  nombre pointer value;
end-pr;
dcl-pr gpBusca pointer extproc(gpClase);
  nombre pointer value;
end-pr;
dcl-pr gpSinNada pointer extproc(gpPiscina);
end-pr;
dcl-pr gpAparato pointer extproc(gpCrea);
end-pr;
dcl-pr gp0 pointer extproc(gpEnvia);
  o pointer value;
  s pointer value;
end-pr;
dcl-pr gp1 pointer extproc(gpEnvia);
  o pointer value;
  s pointer value;
  a pointer value;
end-pr;
dcl-pr gp2 pointer extproc(gpEnvia);
  o pointer value;
  s pointer value;
  a pointer value;
  b pointer value;
end-pr;
dcl-pr gp3 pointer extproc(gpEnvia);
  o pointer value;
  s pointer value;
  a pointer value;
  b pointer value;
  c pointer value;
end-pr;
dcl-pr gpNum int(20) extproc(gpEnvia);     // devuelve un numero
  o pointer value;
  s pointer value;
end-pr;
dcl-pr gpTam pointer extproc(gpEnvia);     // newBufferWithLength:options:
  o pointer value;
  s pointer value;
  a int(20) value;
  b int(20) value;
end-pr;
dcl-pr gpPon pointer extproc(gpEnvia);     // setBuffer:offset:atIndex:
  o pointer value;
  s pointer value;
  a pointer value;
  b int(20) value;
  c int(20) value;
end-pr;

dcl-s gpIntento int(10);            // 1 = abierto, 2 = no se puede
dcl-s gpDev    pointer;
dcl-s gpCola   pointer;
dcl-s gpObra   pointer;             // el programa, listo para usar
dcl-s gpTabla  pointer;             // MTLBuffer con las rondas
dcl-s gpPix    pointer;             // y con los pixeles de todas las plazas
dcl-s gpPixD   pointer;             // donde se ven desde aqui
dcl-s gpOrden  pointer dim(GR_PLAZAS);

dcl-s gpTxt    char(1) dim(8192);   // el programa, segun se escribe
dcl-s gpLargo  int(10);

dcl-proc gpMsg;                     // el nombre de un mensaje
  dcl-pi *n pointer;
    nombre pointer value;
  end-pi;
  return gpLlama(nombre);
end-proc;

dcl-proc gpLinea;
  dcl-pi *n;
    t pointer value;
  end-pi;
  gpLargo += compon(%addr(gpTxt) + gpLargo : '%s%c' : t : 10);
end-proc;

// El programa. a: x e y de cada pixel; t: los tramos (ver grTablas); q: los numeros de las rondas
dcl-proc gpEscribe;
  dcl-s i int(10);
  gpLargo = 0;
  gpLinea('#include <metal_stdlib>');
  gpLinea('using namespace metal;');
  // un par de pasos plegados, como pgPaso: (z*z + v*s - m*p) / 2**16 + k
  gpLinea('inline void par(thread int &v, thread int &z, short4 c, int p, short r) {');
  gpLinea(' int w = z * z + v * c.x; v = ((w - short(short(w) * r) * p) >> 16) + c.y;');
  gpLinea(' w = v * v + z * c.z; z = ((w - short(short(w) * r) * p) >> 16) + c.w; }');
  // dos rondas binarias: el bit alto del factor dice que es un cuadrado, y el de la clave, que es xor
  gpLinea('inline void dos(thread ushort &x, thread ushort &y, ushort4 c) {');
  gpLinea(' ushort m = y * (short(c.x) < 0 ? y : c.x) + c.y; x = short(c.y) < 0 ? x ^ m : x + m;');
  gpLinea(' m = x * (short(c.z) < 0 ? x : c.z) + c.w; y = short(c.w) < 0 ? y ^ m : y + m; }');
  gpLinea('kernel void rondas(device ushort2 *a [[buffer(0)]], constant int *t [[buffer(1)]],');
  gpLinea('  constant ushort4 *q [[buffer(2)]], uint i [[thread_position_in_grid]]) {');
  gpLinea(' uint x = a[i].x, y = a[i].y;');
  gpLinea(' for (int h = 0; h < t[0]; h++) {');
  gpLinea('  constant int *d = t + 1 + h * 24; constant ushort4 *c = q + d[1]; int n = d[2]; uint p = d[3];');
  gpLinea('  if (d[0] == 1) {');
  gpLinea('   constant int *e = d + 5; constant short4 *s = (constant short4 *)c; short r = d[4];');
  gpLinea('   int v = (e[0] * x + e[1] * y + e[2]) % p, z = (e[3] * x + e[4] * y + e[5]) % p; int j = 0;');
  gpLinea('   v = v > int(p / 2) ? v - int(p) : v; z = z > int(p / 2) ? z - int(p) : z;');
  gpLinea('   for (; j + 8 <= n; j += 8) {');
  for i = 0 to 3;
    gpLargo += compon(%addr(gpTxt) + gpLargo : ' par(v, z, s[j / 2 + %d], p, r);' : i);
  endfor;
  gpLinea(' }');
  gpLinea('   for (; j + 2 <= n; j += 2) par(v, z, s[j / 2], p, r);');
  gpLinea('   if (j < n) { short4 k = s[j / 2]; int w = z * z + v * k.x; v = z;');
  gpLinea('    z = ((w - short(short(w) * r) * int(p)) >> 16) + k.y; }');
  gpLinea('   uint f = uint(v + 4 * int(p)) % p, g = uint(z + 4 * int(p)) % p, u = g * g % p; e += 6;');
  gpLinea('   x = (e[0] * f + e[1] * g + e[2] * u + e[3]) % p; y = (e[4] * f + e[5] * g + e[6] * u + e[7]) % p;');
  gpLinea('  } else if (d[0] == 2) {');
  gpLinea('   ushort v = d[4] == 1 ? x : y, z = d[4] == 1 ? y : x;');
  gpLinea('   for (int j = 0; j < n; j += 8) {');
  for i = 0 to 3;
    gpLargo += compon(%addr(gpTxt) + gpLargo : ' dos(v, z, c[j / 2 + %d]);' : i);
  endfor;
  gpLinea(' }');
  gpLinea('   v &= p - 1; z &= p - 1; x = d[4] == 1 ? v : z; y = d[4] == 1 ? z : v;');
  gpLinea('  } else for (int j = 0; j < n; j++) {');
  gpLinea('   uint4 k = uint4(c[j]); uint b = k.x == 1 ? y : x, w = (k.x == 1 ? x : y) + (b * (b * k.y + k.z) + k.w) % p;');
  gpLinea('   w %= p; if (k.x == 1) x = w; else y = w; }');
  gpLinea(' }');
  gpLinea(' a[i] = ushort2(x, y);');
  gpLinea('}');
end-proc;

dcl-proc hiloPrisa;                 // este hilo, por delante de los que calculan
  hiloClase(33 : 0);                // QOS_CLASS_USER_INTERACTIVE
end-proc;

// Abre la grafica, compila el programa y reserva los pixeles. Se intenta una vez
dcl-proc gpAbre;
  dcl-pi *n ind;
  end-pi;
  dcl-s lib pointer;
  dcl-s p   pointer;
  dcl-s cad pointer;
  if gpIntento > 0;
    if gpIntento = 1;
      gpSinNada();
    endif;
    return gpIntento = 1;
  endif;
  gpIntento = 2;
  lib = dlAbre('/usr/lib/libobjc.A.dylib' : 1);
  if lib = *null;
    return *off;
  endif;
  gpEnvia = dlBusca(lib : 'objc_msgSend');
  gpNombra = dlBusca(lib : 'sel_registerName');
  gpClase = dlBusca(lib : 'objc_getClass');
  gpPiscina = dlBusca(lib : 'objc_autoreleasePoolPush');
  lib = dlAbre('/System/Library/Frameworks/Metal.framework/Metal' : 1);
  if lib = *null or gpEnvia = *null or gpNombra = *null or gpClase = *null or gpPiscina = *null;
    return *off;
  endif;
  gpCrea = dlBusca(lib : 'MTLCreateSystemDefaultDevice');
  if gpCrea = *null;
    return *off;
  endif;
  gpSinNada();                          // lo que Metal deje a medias se suelta al acabar el proceso
  gpDev = gpAparato();
  if gpDev = *null;
    return *off;
  endif;
  gpCola = gp0(gpDev : gpMsg('newCommandQueue'));
  gpEscribe();
  cad = gp1(gpBusca('NSString') : gpMsg('stringWithUTF8String:') : %addr(gpTxt));
  if gpCola = *null or cad = *null;
    return *off;
  endif;
  p = gp3(gpDev : gpMsg('newLibraryWithSource:options:error:') : cad : *null : *null);
  if p = *null;
    return *off;
  endif;
  p = gp1(p : gpMsg('newFunctionWithName:')
          : gp1(gpBusca('NSString') : gpMsg('stringWithUTF8String:') : 'rondas'));
  if p = *null;
    return *off;
  endif;
  gpObra = gp2(gpDev : gpMsg('newComputePipelineStateWithFunction:error:') : p : *null);
  if gpObra = *null;
    return *off;
  endif;
  if gpNum(gpObra : gpMsg('maxTotalThreadsPerThreadgroup')) < 256;
    return *off;
  endif;
  gpPix = gpTam(gpDev : gpMsg('newBufferWithLength:options:') : GR_PLAZAS * GR_TROZO * 4 : 0);
  if gpPix = *null;
    return *off;
  endif;
  gpPixD = gp0(gpPix : gpMsg('contents'));
  if gpPixD = *null;
    return *off;
  endif;
  gpIntento = 1;
  return *on;
end-proc;

dcl-proc gpMemoria;                 // sitio para la tabla de rondas, a la vista de los dos
  dcl-pi *n pointer;
    bytes int(20) value;
  end-pi;
  if gpTabla <> *null;
    gp0(gpTabla : gpMsg('release'));
  endif;
  gpTabla = gpTam(gpDev : gpMsg('newBufferWithLength:options:') : bytes : 0);
  if gpTabla = *null;
    return *null;
  endif;
  return gp0(gpTabla : gpMsg('contents'));
end-proc;

dcl-proc gpPixeles;
  dcl-pi *n pointer;
    plaza int(10) value;
  end-pi;
  return gpPixD + (plaza - 1) * GR_TROZO * 4;
end-proc;

dcl-proc gpManda;                   // que haga los n primeros pixeles de la plaza
  dcl-pi *n ind;
    plaza int(10) value;
    n     int(10) value;
  end-pi;
  dcl-s enc    pointer;
  dcl-s grupos int(20) dim(3);
  dcl-s cada   int(20) dim(3);
  gpOrden(plaza) = gp0(gpCola : gpMsg('commandBuffer'));
  if gpOrden(plaza) = *null;
    return *off;
  endif;
  enc = gp0(gpOrden(plaza) : gpMsg('computeCommandEncoder'));
  if enc = *null;
    return *off;
  endif;
  gp1(enc : gpMsg('setComputePipelineState:') : gpObra);
  gpPon(enc : gpMsg('setBuffer:offset:atIndex:') : gpPix : (plaza - 1) * GR_TROZO * 4 : 0);
  gpPon(enc : gpMsg('setBuffer:offset:atIndex:') : gpTabla : 0 : 1);
  gpPon(enc : gpMsg('setBuffer:offset:atIndex:') : gpTabla : GR_CABEZA : 2);
  grupos(1) = %div(n + 255 : 256);
  grupos(2) = 1;
  grupos(3) = 1;
  cada(1) = 256;
  cada(2) = 1;
  cada(3) = 1;
  // un MTLSize son tres enteros: en ARM64 va por referencia
  gp2(enc : gpMsg('dispatchThreadgroups:threadsPerThreadgroup:') : %addr(grupos) : %addr(cada));
  gp0(enc : gpMsg('endEncoding'));
  gp0(gpOrden(plaza) : gpMsg('commit'));
  return *on;
end-proc;

dcl-proc gpEspera;                  // *on si ya estan, y bien
  dcl-pi *n ind;
    plaza int(10) value;
  end-pi;
  gp0(gpOrden(plaza) : gpMsg('waitUntilCompleted'));
  return gpNum(gpOrden(plaza) : gpMsg('status')) = 4;      // MTLCommandBufferStatusCompleted
end-proc;
