**FREE
// Fiuu-Boom: aqui no hay grafica con la que hablar (ver metal_macos.rpgle y grafica.rpgle).
dcl-c HAY_GRAFICA 0;

dcl-proc gpAbre;
  dcl-pi *n ind;
  end-pi;
  return *off;
end-proc;

dcl-proc gpMemoria;
  dcl-pi *n pointer;
    bytes int(20) value;
  end-pi;
  return *null;
end-proc;

dcl-proc gpPixeles;
  dcl-pi *n pointer;
    plaza int(10) value;
  end-pi;
  return *null;
end-proc;

dcl-proc gpManda;
  dcl-pi *n ind;
    plaza int(10) value;
    n     int(10) value;
  end-pi;
  return *off;
end-proc;

dcl-proc gpEspera;
  dcl-pi *n ind;
    plaza int(10) value;
  end-pi;
  return *off;
end-proc;

dcl-proc hiloPrisa;
end-proc;
