import { useEffect } from "react"
import { useLocation } from "react-router-dom"

// Mfumo ukifunguliwa ndani ya Owner Center (security.ajplussecurity.co.tz),
// tunaiambia Owner uko ukurasa gani ili akumbuke ukirudi.
const OWNER_ORIGIN = "https://security.ajplussecurity.co.tz"

export default function EmbedBridge() {
  const location = useLocation()
  useEffect(function () {
    if (window.parent === window) return
    try {
      window.parent.postMessage(
        { type: "ajp-cm-route", path: location.pathname + location.search },
        OWNER_ORIGIN
      )
    } catch (e) { /* hakuna shida */ }
  }, [location.pathname, location.search])
  return null
}
