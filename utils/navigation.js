import {
  Squares2X2Icon,
  CubeIcon,
  FolderIcon,
  CalendarDaysIcon,
  RectangleStackIcon,
  ClipboardDocumentListIcon,
  QueueListIcon,
  BanknotesIcon,
  ShoppingCartIcon,
  TruckIcon,
  ChartBarIcon,
  WalletIcon,
  Cog6ToothIcon,
  CodeBracketSquareIcon,
  ArrowPathRoundedSquareIcon,
  ServerStackIcon,
  KeyIcon,
  UsersIcon
} from '@heroicons/vue/24/outline'
import { OPS_ROLES, USER_ROLES } from '~/utils/roles.js'

// Sidebar v2: 6 grup. Produk/Perlengkapan/Peralatan digabung di "Stok" (tab), Katalog
// Supplier di "Pembelian" (tab). URL lama tetap berlaku; `match` menandai menu aktif.
export const navigationGroups = [
  {
    id: 'utama',
    label: 'Utama',
    items: [
      { to: '/', label: 'Dashboard', icon: Squares2X2Icon, roles: USER_ROLES },
      { to: '/calendar', label: 'Kalender', icon: CalendarDaysIcon, roles: OPS_ROLES },
      { to: '/customers', label: 'Pelanggan', icon: UsersIcon, roles: OPS_ROLES, keywords: 'klien kontak whatsapp pengirim transfer' }
    ]
  },
  {
    id: 'cctv',
    label: 'Pekerjaan CCTV',
    technicianLabel: 'Pekerjaan',
    items: [
      { to: '/rab', label: 'RAB & Penawaran', icon: ClipboardDocumentListIcon, roles: OPS_ROLES },
      { to: '/packages', label: 'Paket', icon: RectangleStackIcon, roles: OPS_ROLES },
      { to: '/projects', label: 'Proyek', technicianLabel: 'Proyek saya', icon: FolderIcon, roles: USER_ROLES },
      { to: '/access', label: 'Akses Perangkat', icon: KeyIcon, roles: OPS_ROLES, keywords: 'password nvr dvr kamera wifi serah terima' },
      { to: '/wages', label: 'Upah', icon: BanknotesIcon, roles: ['technician'] }
    ]
  },
  {
    id: 'sistem-proyek',
    label: 'Proyek Sistem',
    items: [
      { to: '/system-projects', label: 'Proyek Sistem', icon: CodeBracketSquareIcon, roles: OPS_ROLES },
      { to: '/subscriptions', label: 'Langganan', icon: ArrowPathRoundedSquareIcon, roles: OPS_ROLES },
      { to: '/coolify', label: 'Server Coolify', icon: ServerStackIcon, roles: ['admin'], keywords: 'aplikasi backup deploy cpu ram disk' }
    ]
  },
  {
    id: 'stok',
    label: 'Stok & Pembelian',
    items: [
      { to: '/products', label: 'Stok', icon: CubeIcon, roles: OPS_ROLES, match: ['/materials', '/machines', '/stock-count'], keywords: 'produk perlengkapan peralatan barang aset opname' },
      { to: '/jasa', label: 'Jasa', icon: QueueListIcon, roles: OPS_ROLES },
      { to: '/purchases', label: 'Pembelian', icon: TruckIcon, roles: OPS_ROLES, match: ['/catalog'], keywords: 'katalog supplier', syncDot: true }
    ]
  },
  {
    id: 'keuangan',
    label: 'Keuangan',
    items: [
      { to: '/sales', label: 'Penjualan & Invoice', icon: ShoppingCartIcon, roles: OPS_ROLES },
      { to: '/expenses', label: 'Pengeluaran', icon: BanknotesIcon, roles: OPS_ROLES },
      { to: '/capital', label: 'Modal Usaha', icon: WalletIcon, roles: OPS_ROLES },
      { to: '/reports', label: 'Laporan', icon: ChartBarIcon, roles: OPS_ROLES }
    ]
  },
  {
    id: 'sistem',
    label: 'Sistem',
    items: [{ to: '/settings', label: 'Pengaturan', icon: Cog6ToothIcon, roles: OPS_ROLES }]
  }
]

// Tab bersama di halaman yang digabung dalam satu menu.
export const STOCK_TABS = [
  { to: '/products', label: 'Barang jual', countKey: 'products' },
  { to: '/materials', label: 'Perlengkapan pasang', countKey: 'materials' },
  { to: '/machines', label: 'Aset alat', countKey: 'machines' }
]
export const PURCHASE_TABS = [
  { to: '/purchases', label: 'Pembelian', countKey: 'purchases' },
  { to: '/catalog', label: 'Katalog supplier', syncDot: true }
]

export function navItemActive(item, path) {
  const hit = (to) => (to === '/' ? path === '/' : path === to || path.startsWith(`${to}/`))
  return hit(item.to) || (item.match || []).some(hit)
}

/** Kelompok menu yang cocok dengan kata kunci; kelompok kosong dibuang. */
export function filterNavigation(groups, text) {
  const query = String(text || '').trim().toLocaleLowerCase('id')
  if (!query) return groups
  return groups
    .map((group) => ({
      ...group,
      items: group.items.filter((item) => `${group.label} ${item.label} ${item.keywords || ''}`.toLocaleLowerCase('id').includes(query))
    }))
    .filter((group) => group.items.length)
}

// Bilah bawah di HP; menu lain dibuka lewat tombol "Menu".
export function bottomNavForRole(role) {
  if (role === 'technician') {
    return [
      { to: '/', label: 'Beranda', icon: Squares2X2Icon },
      { to: '/projects', label: 'Proyek saya', icon: FolderIcon },
      { to: '/wages', label: 'Upah', icon: BanknotesIcon }
    ]
  }
  return [
    { to: '/', label: 'Beranda', icon: Squares2X2Icon },
    { to: '/rab', label: 'RAB', icon: ClipboardDocumentListIcon },
    { to: '/projects', label: 'Proyek', icon: FolderIcon },
    { to: '/sales', label: 'Keuangan', icon: BanknotesIcon, match: ['/expenses', '/capital', '/reports'] }
  ]
}

export function navigationForRole(role) {
  const current = role || 'staff'
  return navigationGroups
    .map((group) => ({
      ...group,
      label: current === 'technician' && group.technicianLabel ? group.technicianLabel : group.label,
      items: group.items
        .filter((item) => (item.roles || USER_ROLES).includes(current))
        .map((item) => ({
          ...item,
          label: current === 'technician' && item.technicianLabel ? item.technicianLabel : item.label
        }))
    }))
    .filter((group) => group.items.length)
}
