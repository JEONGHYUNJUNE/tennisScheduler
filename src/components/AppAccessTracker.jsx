import { useEffect } from 'react'
import { useAuth } from '../contexts/AuthContext'
import { trackAppOpens } from '../services/appOpenTracker'
import { recordMyAppOpen } from '../services/memberAccessService'

export default function AppAccessTracker() {
  const { profile } = useAuth()
  useEffect(() => {
    if (!profile?.id || profile.is_active === false) return undefined
    return trackAppOpens({ documentTarget: document, windowTarget: window, record: recordMyAppOpen })
  }, [profile?.id, profile?.is_active])
  return null
}
