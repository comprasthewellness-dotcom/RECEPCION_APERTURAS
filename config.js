// Conexión a Supabase (Project Settings → API). Estos dos datos son públicos por diseño:
// las tablas solo se tocan a traves de las funciones rx_* de la base, no con esta clave.
// NO pegue aquí la clave "service_role".
window.RX_CFG = {
  url: 'https://qiylhzsjupxpiwexyyea.supabase.co',      // ej.: https://abcdefgh.supabase.co
  key: 'sb_publishable_EhMNziymQQnXiPW4wLOFAQ_UDmJm7I4'      // la clave "anon" / "public" (o "publishable")
};
