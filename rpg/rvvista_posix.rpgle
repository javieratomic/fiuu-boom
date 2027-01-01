**FREE
// En POSIX, --linux se maneja en la terminal del sistema.
dcl-proc rvVistaAbre;
  dcl-pi *n ind;
  end-pi;
  return *off;
end-proc;
dcl-proc rvVistaCierra;
end-proc;
dcl-proc rvVistaCsi;
  dcl-pi *n;
    c int(10) value;
    a int(10) value;
    b int(10) value;
  end-pi;
end-proc;
dcl-proc rvVistaLetra;
  dcl-pi *n;
    c int(10) value;
  end-pi;
end-proc;
dcl-proc rvVistaEventos;
  dcl-pi *n;
    ahora float(8) value;
  end-pi;
end-proc;
