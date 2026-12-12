import { getMemberLastAccess } from '../services/memberAccessService'
import { useEffect, useState } from 'react'
import LoadingState from '../components/LoadingState'
import { getMembers, updateMember } from '../services/memberService'
import { formatTennisExperience } from '../utils/tennisExperience'

export default function MembersPage() {
  const [members, setMembers] = useState([])
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState('')
  const [updatingId, setUpdatingId] = useState('')
  const [lastAccess, setLastAccess] = useState({})
  const [accessError, setAccessError] = useState('')

  const load = () => getMembers().then(setMembers).catch((err) => setError(err.message)).finally(() => setLoading(false))

  useEffect(() => {
    load()
    getMemberLastAccess().then(setLastAccess).catch(() => setAccessError('마지막 접속 정보를 불러오지 못했습니다. 새로고침해 주세요.'))
  }, [])

  const handleUpdate = async (memberId, updates) => {
    setUpdatingId(memberId)
    setError('')
    try {
      const updated = await updateMember(memberId, updates)
      setMembers((current) => current.map((member) => (member.id === memberId ? updated : member)))
    } catch (err) {
      setError(err.message)
    } finally {
      setUpdatingId('')
    }
  }

  return (
    <>
      <div className="page-heading main-heading">
        <div>
          <p className="eyebrow">ADMIN</p>
          <h1>멤버관리</h1>
          <p className="heading-copy">회원 역할과 활성 상태를 관리합니다. 마지막 접속은 앱을 열거나 다시 돌아온 시각이며, 한국 시간 기준입니다.</p>
        </div>
      </div>

      {loading && <LoadingState message="멤버를 불러오는 중입니다." />}
      {error && <p className="error">{error}</p>}

      {accessError && <p className="error">{accessError}</p>}
      {!loading && (
        <section className="member-card">
          <div className="member-table admin-access-table">
            <div className="member-row member-row-head">
              <span>이름</span>
              <span>아이디</span>
              <span>테니스 시작일</span>
              <span>구력</span>
              <span>직책</span>
              <span>권한</span>
              <span>상태</span>
              <span>마지막 접속 (한국 시간)</span>
            </div>
            {members.map((member) => (
              <div className="member-row" key={member.id}>
                <strong>{member.name || '-'}</strong>
                <span>{member.user_id}</span>
                <span>{member.tennis_start_date || '-'}</span>
                <span>{formatTennisExperience(member.tennis_start_date)}</span>
                <select
                  value={member.club_position || ''}
                  disabled={updatingId === member.id}
                  onChange={(event) => handleUpdate(member.id, { club_position: event.target.value })}
                >
                  <option value="">미지정</option>
                  <option value="회장">회장</option>
                  <option value="부회장">부회장</option>
                  <option value="총무">총무</option>
                  <option value="경기이사">경기이사</option>
                </select>
                <select
                  value={member.role || 'member'}
                  disabled={updatingId === member.id}
                  onChange={(event) => handleUpdate(member.id, { role: event.target.value })}
                >
                  <option value="member">member</option>
                  <option value="admin">admin</option>
                </select>
                <button
                  className={member.is_active === false ? 'secondary-button' : 'primary-button'}
                  disabled={updatingId === member.id}
                  onClick={() => handleUpdate(member.id, { is_active: member.is_active === false })}
                >
                  {member.is_active === false ? '비활성' : '활성'}
                </button>
                <span>{accessError ? '조회 실패' : lastAccess[member.id]
                  ? new Intl.DateTimeFormat('ko-KR', { timeZone: 'Asia/Seoul', year: 'numeric', month: '2-digit', day: '2-digit', hour: '2-digit', minute: '2-digit', hour12: false }).format(new Date(lastAccess[member.id]))
                  : '기록 없음'}</span>
              </div>
            ))}
          </div>
        </section>
      )}
    </>
  )
}
