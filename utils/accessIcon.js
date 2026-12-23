import { CameraIcon, DevicePhoneMobileIcon, KeyIcon, LockClosedIcon, ServerIcon, ServerStackIcon, WifiIcon } from '@heroicons/vue/24/outline'

const ICONS = { recorder: ServerIcon, camera: CameraIcon, wifi: WifiIcon, app: DevicePhoneMobileIcon, server: ServerStackIcon, technician: LockClosedIcon }
export const accessIcon = (kind) => ICONS[kind] || KeyIcon
